import 'package:flutter/material.dart';
import '../models/ueh_models.dart';
import '../services/ueh_api.dart';
import 'app_drawer.dart';
import 'common_ui.dart';
import 'news_screens.dart';

/// Danh mục tin của API (cat_uid). Tên ở đây chỉ dùng khi API chưa trả về tên.
const newsCategories = <(int, String)>[
  (219, 'Cuộc sống UEH'),
  (220, 'Khoa học - Góc nhìn chuyên gia'),
  (221, 'Báo chí nói về UEH'),
  (222, 'Tuyển sinh & Hướng nghiệp'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.loadFeatured, this.loadCategory});

  /// Optional loaders for deterministic widget tests; default to the live API.
  final Future<List<NewsArticle>> Function()? loadFeatured;
  final Future<NewsPage> Function(int categoryId)? loadCategory;

  @override State<HomeScreen> createState()=>_HomeScreenState();
}

class _HomeData {
  const _HomeData({required this.featured,required this.previews});
  final NewsArticle? featured;
  /// Bài xem trước của từng danh mục; null nếu danh mục chưa tải được.
  final Map<int,NewsArticle?> previews;
}

class _HomeScreenState extends State<HomeScreen>{
  late Future<_HomeData> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetch();
  }

  // Trang chủ chỉ lấy tin nổi bật và 1 bài xem trước mỗi danh mục.
  // Danh sách đầy đủ chỉ tải khi người dùng mở danh mục.
  Future<_HomeData> _fetch() async {
    final list=await (widget.loadFeatured?.call() ?? UehApi.instance.featuredNews());
    final featured=list.where((n)=>n.isFeatured).firstOrNull ?? list.firstOrNull;
    final previews=await Future.wait([
      for(final (id,_) in newsCategories) _preview(id,skipUid:featured?.uid),
    ]);
    return _HomeData(featured:featured,previews:{
      for(var i=0;i<newsCategories.length;i++) newsCategories[i].$1:previews[i],
    });
  }

  Future<NewsArticle?> _preview(int categoryId,{int? skipUid}) async {
    try {
      final page=await (widget.loadCategory?.call(categoryId) ??
        UehApi.instance.categoryNews(categoryId,limit:2));
      return page.items.where((n)=>n.uid!=skipUid).firstOrNull ?? page.items.firstOrNull;
    } catch (_) {return null;}
  }

  void _reload() {
    setState(() {
      _future = _fetch();
    });
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar('Trang chủ',actions:[reloadAction(_reload)]),
    drawer:const AppDrawer(),
    body:RefreshIndicator(onRefresh:()async{_reload();try{await _future;}catch(_){}},
      child:FutureBuilder<_HomeData>(future:_future,builder:(ctx,snap){
        if(snap.connectionState!=ConnectionState.done) return const Center(child:CircularProgressIndicator());
        if(snap.hasError)return ErrorMessage(message:'Không tải được tin tức: ${snap.error}',retry:_reload);
        final data=snap.data!;
        final featured=data.featured;
        return ListView(padding:const EdgeInsets.fromLTRB(16,16,16,24),
          physics:const AlwaysScrollableScrollPhysics(),children:[
          if(featured!=null) _FeaturedCard(article:featured,onTap:()=>_openArticle(context,featured)),
          for(final (id,fallback) in newsCategories) _CategoryCard(
            title:_categoryName(id,fallback,data),preview:data.previews[id],
            onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CategoryNewsScreen(
              categoryId:id,title:_categoryName(id,fallback,data))))),
        ]);
      })),bottomNavigationBar:const UehBottomNav(index:0),
  );

  void _openArticle(BuildContext context,NewsArticle item)=>Navigator.push(context,
    MaterialPageRoute(builder:(_)=>NewsDetailScreen(uid:item.uid)));

  String _categoryName(int id,String fallback,_HomeData data) {
    final name=data.previews[id]?.category ?? '';
    return name.isNotEmpty ? name : fallback;
  }
}

class _FeaturedCard extends StatelessWidget {
  const _FeaturedCard({required this.article,required this.onTap});
  final NewsArticle article;
  final VoidCallback onTap;
  @override Widget build(BuildContext context)=>Card(margin:const EdgeInsets.only(bottom:20),
    clipBehavior:Clip.antiAlias,shape:const RoundedRectangleBorder(),
    child:InkWell(onTap:onTap,child:Stack(alignment:Alignment.bottomLeft,children:[
      NetworkPicture(url:article.backgroundImage??article.thumbnailImage,height:210),
      Container(width:double.infinity,padding:const EdgeInsets.fromLTRB(16,12,16,14),
        color:uehTeal.withValues(alpha:0.85),
        child:Text(article.title,maxLines:2,overflow:TextOverflow.ellipsis,
          style:const TextStyle(color:Colors.white,fontWeight:FontWeight.bold,fontSize:17))),
    ])));
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.title,required this.preview,required this.onTap});
  final String title;
  final NewsArticle? preview;
  final VoidCallback onTap;
  @override Widget build(BuildContext context)=>Card(margin:const EdgeInsets.only(bottom:20),
    color:Colors.white,surfaceTintColor:Colors.white,elevation:2,shape:const RoundedRectangleBorder(),
    child:InkWell(onTap:onTap,child:Padding(padding:const EdgeInsets.fromLTRB(22,20,18,22),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Expanded(child:Text(title.toUpperCase(),style:const TextStyle(
            color:Color(0xFF0B4A4F),fontSize:17,fontWeight:FontWeight.w800))),
          const Icon(Icons.chevron_right,color:Color(0xFF0B4A4F)),
        ]),
        if(preview!=null) ...[
          sdgIcons(preview!.sdgs),
          const SizedBox(height:8),
          Text(preview!.title,maxLines:3,overflow:TextOverflow.ellipsis,textAlign:TextAlign.justify,
            style:const TextStyle(fontSize:17,height:1.45)),
        ],
      ]))));
}
