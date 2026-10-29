import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/models/ueh_models.dart';
import 'package:flutter_application_1/widgets/account_screen.dart';
import 'package:flutter_application_1/widgets/home_screen.dart';
import 'package:flutter_application_1/widgets/news_screens.dart';

final _student = StudentInfo.fromJson({
  'mssv': '123',
  'hoVaTen': 'Sinh viên kiểm thử',
  'gioiTinh': false,
});

void main() {
  testWidgets('Home starts API loading and refreshes without setState Future errors',
      (tester) async {
    var calls = 0;
    final categoryCalls = <int>[];
    Future<List<NewsArticle>> loadFeatured() async {
      calls++;
      return <NewsArticle>[];
    }

    Future<NewsPage> loadCategory(int categoryId) async {
      categoryCalls.add(categoryId);
      return NewsPage.fromJson({
        'total': 1,
        'items': [
          {
            'uid': categoryId,
            'cat_uid': categoryId,
            'category_name': 'Danh mục $categoryId',
            'title': 'Bài mới $categoryId',
            'sdgs': <int>[],
          },
        ],
      });
    }

    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(loadFeatured: loadFeatured, loadCategory: loadCategory),
    ));
    await tester.pump();

    expect(find.text('DANH MỤC 219'), findsOneWidget);
    expect(find.text('Bài mới 219'), findsOneWidget);
    expect(categoryCalls, [219, 220, 221, 222]);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Làm mới'));
    await tester.pump();

    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Account loads student without setState Future errors',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: AccountScreen(
        hasSession: () async => true,
        loadStudent: () async => _student,
      ),
    ));
    await tester.pump();

    expect(find.text('Sinh viên kiểm thử'), findsOneWidget);
    expect(find.text('MSSV: 123'), findsOneWidget);
    expect(find.byTooltip('Đăng xuất'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Account shows login form without session, then student card',
      (tester) async {
    var loggedIn = false;
    await tester.pumpWidget(MaterialApp(
      home: AccountScreen(
        hasSession: () async => loggedIn,
        loadStudent: () async => _student,
        login: (mssv, password) async {
          expect(mssv, '123');
          loggedIn = true;
        },
      ),
    ));
    await tester.pump();

    expect(find.text('Chào mừng đến với UEH'), findsOneWidget);
    expect(find.byTooltip('Đăng xuất'), findsNothing);

    await tester.enterText(find.byType(TextFormField).at(0), '123');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.ensureVisible(find.text('ĐĂNG NHẬP'));
    await tester.tap(find.text('ĐĂNG NHẬP'));
    await tester.pumpAndSettle();

    expect(find.text('Sinh viên kiểm thử'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('News detail loads HTML without setState Future errors',
      (tester) async {
    final item = NewsArticle.fromJson({
      'uid': 7,
      'cat_uid': 219,
      'category_name': 'Tin UEH',
      'title': 'Tin kiểm thử',
      'short_desc': 'Mô tả',
      'sdgs': <int>[],
      'is_featured': false,
      'content': '<p>Nội dung kiểm thử</p>',
    });

    await tester.pumpWidget(MaterialApp(
      home: NewsDetailScreen(
        uid: 7,
        loadDetail: (uid) async {
          expect(uid, 7);
          return item;
        },
      ),
    ));
    await tester.pump();

    expect(find.text('Tin kiểm thử'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
