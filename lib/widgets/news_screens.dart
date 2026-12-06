import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import '../models/ueh_models.dart';
import '../services/ueh_api.dart';
import 'common_ui.dart';

class CategoryNewsScreen extends StatefulWidget {
  const CategoryNewsScreen({super.key,required this.categoryId,required this.title});
  final int categoryId;
  final String title;
  @override State<CategoryNewsScreen> createState()=>_CategoryNewsScreenState();
}
class _CategoryNewsScreenState extends State<CategoryNewsScreen>{
  final _scroll=ScrollController();
  final _items=<NewsArticle>[];
  bool _loading=false,_exhausted=false;
  String? _error;
  int _offset=0,_total=0;
  static const _limit=20;
  @override void initState(){super.initState();_scroll.addListener(_onScroll);_fetch();}
  @override void dispose(){_scroll.dispose();super.dispose();}
  void _onScroll(){if(_scroll.hasClients && _scroll.position.extentAfter < 350) _fetch();}
  Future<void> _fetch()async{
    if(_loading||_exhausted)return;
    setState((){_loading=true;_error=null;});
    try {
      final page=await UehApi.instance.categoryNews(widget.categoryId,limit:_limit,offset:_offset);
      if(!mounted)return;
      setState((){
        _items.addAll(page.items);
        _offset+=page.items.length;
        _total=page.total;
        _exhausted=page.items.isEmpty || _offset>=_total;
      });
    }catch(e){if(mounted)setState(()=>_error='$e');}
    finally{if(mounted)setState(()=>_loading=false);}
  }
  Future<void> _refresh()async{
    setState((){_items.clear();_offset=0;_total=0;_exhausted=false;_error=null;});
    await _fetch();
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar(widget.title,showMenu:false,actions:[reloadAction(_refresh)]),
    body:RefreshIndicator(onRefresh:_refresh,child:ListView.builder(
      controller:_scroll,physics:const AlwaysScrollableScrollPhysics(),
      padding:const EdgeInsets.only(bottom:16),
      itemCount:_items.length+2,itemBuilder:(context,i){
        if(i==0)return _breadcrumb(context);
        if(i==_items.length+1){
          if(_loading)return const Padding(padding:EdgeInsets.all(24),child:Center(child:CircularProgressIndicator()));
          if(_error!=null)return ErrorMessage(message:_error!,retry:_fetch);
          if(_items.isEmpty)return const Padding(padding:EdgeInsets.all(35),child:Center(child:Text('Danh mục hiện chưa có tin.')));
          return Padding(padding:const EdgeInsets.all(24),child:Center(child:Text('Đã tải ${_items.length}/$_total tin')));
        }
        final article=_items[i-1];
        return _ArticleCard(article:article,
          onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>NewsDetailScreen(uid:article.uid))));
      })),
    bottomNavigationBar:const UehBottomNav(index:0),
  );

  Widget _breadcrumb(BuildContext context)=>Padding(padding:const EdgeInsets.fromLTRB(18,18,18,6),
    child:Row(children:[
      InkWell(onTap:()=>Navigator.maybePop(context),
        child:const Text('Trang chủ',style:TextStyle(fontSize:17,color:Colors.black87))),
      const Icon(Icons.chevron_right,size:18,color:Colors.grey),
      Expanded(child:Text(widget.title,overflow:TextOverflow.ellipsis,
        style:const TextStyle(fontSize:17,color:uehTeal))),
    ]));
}

class _ArticleCard extends StatelessWidget {
  const _ArticleCard({required this.article,required this.onTap});
  final NewsArticle article;
  final VoidCallback onTap;
  @override Widget build(BuildContext context)=>Card(margin:const EdgeInsets.fromLTRB(16,10,16,10),
    color:Colors.white,surfaceTintColor:Colors.white,elevation:2,shape:const RoundedRectangleBorder(),
    child:InkWell(onTap:onTap,child:Padding(padding:const EdgeInsets.fromLTRB(18,18,18,20),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(article.title,style:const TextStyle(color:uehTeal,fontSize:19,fontWeight:FontWeight.bold,height:1.3)),
        const SizedBox(height:14),
        Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Expanded(flex:11,child:NetworkPicture(url:article.thumbnailImage??article.backgroundImage,height:110)),
          const SizedBox(width:12),
          Expanded(flex:9,child:sdgIcons(article.sdgs,size:30)),
        ]),
        if(article.summary.isNotEmpty) Padding(padding:const EdgeInsets.only(top:12),
          child:Text(article.summary,maxLines:4,overflow:TextOverflow.ellipsis,textAlign:TextAlign.justify,
            style:const TextStyle(fontSize:15.5,height:1.45))),
      ]))));
}

class NewsDetailScreen extends StatefulWidget {
  const NewsDetailScreen({super.key,required this.uid, this.loadDetail});
  final int uid;

  /// Optional loader for widget tests; uses the live API in production.
  final Future<NewsArticle> Function(int uid)? loadDetail;

  @override State<NewsDetailScreen> createState()=>_NewsDetailScreenState();
}
class _NewsDetailScreenState extends State<NewsDetailScreen>{
  late Future<NewsArticle> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetchDetail();
  }

  Future<NewsArticle> _fetchDetail() =>
      widget.loadDetail?.call(widget.uid) ?? UehApi.instance.newsDetail(widget.uid);

  void _reload() {
    setState(() {
      _future = _fetchDetail();
    });
  }
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar('Chi tiết tin tức',showMenu:false,actions:[reloadAction(_reload)]),
    body:FutureBuilder<NewsArticle>(future:_future,builder:(ctx,snap){
      if(snap.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());
      if(snap.hasError)return ErrorMessage(message:'${snap.error}',retry:_reload);
      final n=snap.data!;
      return ListView(padding:const EdgeInsets.all(17),children:[
        Text(n.category.toUpperCase(),style:const TextStyle(color:uehOrange,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),Text(n.title,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w800)),
        const SizedBox(height:12),NetworkPicture(url:n.backgroundImage??n.thumbnailImage,height:220),
        const SizedBox(height:18),Text(n.summary,style:const TextStyle(fontWeight:FontWeight.w500,fontSize:16)),
        const SizedBox(height:12),HtmlWidget(n.content??'<p>Chưa có nội dung bài viết.</p>'),
      ]);
    }),
  );
}