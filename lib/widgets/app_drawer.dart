import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/ueh_models.dart';
import '../services/menu_cache.dart';
import '../services/ueh_api.dart';
import 'common_ui.dart';

class AppDrawer extends StatefulWidget {
  const AppDrawer({super.key});
  @override State<AppDrawer> createState()=>_AppDrawerState();
}
class _AppDrawerState extends State<AppDrawer>{
  List<MenuNavItem> _items=[];
  bool _loading=true;
  String? _error;
  @override void initState(){super.initState();_load();}
  Future<void> _load() async {
    // SQLite -> render immediately, network -> sync/update when available.
    try {
      final local=await MenuCache.instance.read();
      if(mounted)setState((){_items=local;_loading=false;});
    }catch(e){if(mounted)setState((){_error='Không mở được menu cache: $e';_loading=false;});}
    try {
      final remote=await MenuCache.instance.refresh();
      if(mounted)setState((){_items=remote;_error=null;_loading=false;});
    } on SessionExpiredException {
      // Menu API cần đăng nhập; vẫn dùng menu đã lưu, không rời trang đang xem.
      if(mounted)setState((){_error=_items.isEmpty?'Đăng nhập ở tab Tài khoản để tải menu.':null;_loading=false;});
    }catch(e){if(mounted)setState((){_error='$e';_loading=false;});}
  }
  // Font Awesome v11 returns FaIconData, not Flutter's IconData.
  static final _icons=<String,FaIconData>{
    'newspaper':FontAwesomeIcons.newspaper,
    'calendardays':FontAwesomeIcons.calendarDays,
    'calendar':FontAwesomeIcons.calendarDays,
    'calendarweek':FontAwesomeIcons.calendarWeek,
    'chartline':FontAwesomeIcons.chartLine,
    'graduationcap':FontAwesomeIcons.graduationCap,
    'idbadge':FontAwesomeIcons.idBadge,
    'facesmile':FontAwesomeIcons.faceSmile,
    'filelines':FontAwesomeIcons.fileLines,
    'filepen':FontAwesomeIcons.filePen,
    'phone':FontAwesomeIcons.phone,
    'circlecheck':FontAwesomeIcons.circleCheck,
    'heartpulse':FontAwesomeIcons.heartPulse,
    'headset':FontAwesomeIcons.headset,
    'coins':FontAwesomeIcons.coins,
    'user':FontAwesomeIcons.user,
    'qrcode':FontAwesomeIcons.qrcode,
    'clipboardcheck':FontAwesomeIcons.clipboardCheck,
    'bell':FontAwesomeIcons.bell,
    'map':FontAwesomeIcons.map,
    'leaf':FontAwesomeIcons.leaf,
  };
  Widget _icon(String name)=>SizedBox(width:28,child:Center(child:FaIcon(
    _icons[name.toLowerCase()]??FontAwesomeIcons.circleQuestion,size:22,color:uehTeal)));

  Future<void> _select(MenuNavItem item)async {
    Navigator.pop(context);
    if(item.name.toLowerCase().contains('tin tức')){context.go('/home');return;}
    final link=Uri.tryParse(item.url);
    if(link!=null && (link.scheme=='http'||link.scheme=='https')) {
      if(!await launchUrl(link,mode:LaunchMode.externalApplication) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Không mở được liên kết này')));
      }
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context)..hideCurrentSnackBar()..showSnackBar(
        SnackBar(content: Text('${item.name}: chức năng hiện chưa khả dụng.')),
      );
    }
  }
  // Nút Back của Android đóng Drawer thay vì thoát ứng dụng.
  @override Widget build(BuildContext context)=>PopScope(canPop:false,
    onPopInvokedWithResult:(didPop,_){if(!didPop)Scaffold.of(context).closeDrawer();},
    child:_drawer());

  Widget _drawer()=>Drawer(backgroundColor:Colors.white,surfaceTintColor:Colors.transparent,
    // DrawerHeader tự chừa vùng status bar và tô nền xanh cho vùng này.
    child:SafeArea(top:false,child:ListView(padding:EdgeInsets.zero,children:[
      DrawerHeader(margin:EdgeInsets.zero,decoration:const BoxDecoration(color:uehTeal),
        child:Center(child:Image.asset('assets/img/logo-header.png',fit:BoxFit.contain,semanticLabel:'Logo UEH',
          errorBuilder:(_,_,_)=>const Text('UEH STUDENT',style:TextStyle(color:Colors.white,fontSize:22,fontWeight:FontWeight.bold))))),
      if(_loading)const LinearProgressIndicator(),
      if(_error!=null)Padding(padding:const EdgeInsets.all(16),child:Text(_error!,
        style:const TextStyle(fontSize:13,color:Colors.grey))),
      for(final item in _items) ListTile(tileColor:Colors.white,
        contentPadding:const EdgeInsets.symmetric(horizontal:20,vertical:4),
        leading:_icon(item.iconName),
        title:Text(item.name,style:const TextStyle(color:Colors.black87,fontSize:16)),
        onTap:()=>_select(item)),
    ])));
}
