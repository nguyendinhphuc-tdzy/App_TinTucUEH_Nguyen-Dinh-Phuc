import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';

const uehTeal=Color(0xFF005A68);
const uehOrange=Color(0xFFFF6F00);
const uehTealDark=Color(0xFF003E49);

/// AppBar dùng chung: nền xanh UEH, nút menu FontAwesome mở Drawer.
/// Màn hình được push (chi tiết tin, danh mục) đặt [showMenu] = false để có nút Back.
AppBar uehAppBar(String title,{List<Widget>? actions,bool showMenu=true})=>AppBar(
  title:Text(title),centerTitle:true,
  backgroundColor:uehTeal,foregroundColor:Colors.white,surfaceTintColor:Colors.transparent,
  leading:showMenu?Builder(builder:(context)=>IconButton(tooltip:'Mở menu',
    icon:const FaIcon(FontAwesomeIcons.bars,size:22),
    onPressed:()=>Scaffold.of(context).openDrawer())):null,
  actions:actions,
);

/// Nút tải lại dùng chung cho AppBar.
Widget reloadAction(VoidCallback? onPressed)=>IconButton(tooltip:'Làm mới',onPressed:onPressed,
  icon:const FaIcon(FontAwesomeIcons.rotateRight,size:20));

class UehBottomNav extends StatelessWidget {
  const UehBottomNav({super.key,required this.index});
  final int index;
  static const _routes=['/home','/notifications','/attendance','/account'];
  static const _items=<(String,FaIconData)>[
    ('Trang chủ',FontAwesomeIcons.house),
    ('Thông báo',FontAwesomeIcons.bell),
    ('Điểm danh',FontAwesomeIcons.clipboardCheck),
    ('Tài khoản',FontAwesomeIcons.user),
  ];
  // Các tab khác Trang chủ: nút Back quay về Trang chủ thay vì thoát ứng dụng.
  @override Widget build(BuildContext context) => index==0 ? _bar(context) : PopScope(canPop:false,
    onPopInvokedWithResult:(didPop,_){if(!didPop)context.go('/home');},
    child:_bar(context));

  Widget _bar(BuildContext context) => BottomNavigationBar(
    type:BottomNavigationBarType.fixed,backgroundColor:Colors.white,
    selectedItemColor:uehTeal,unselectedItemColor:Colors.grey.shade600,
    selectedFontSize:12,unselectedFontSize:12,showUnselectedLabels:true,
    currentIndex:index,
    onTap:(value){if(value!=index) context.go(_routes[value]);},
    items:[
      for(final (label,icon) in _items) BottomNavigationBarItem(
        icon:Padding(padding:const EdgeInsets.only(bottom:4),child:FaIcon(icon,size:22)),
        label:label,tooltip:label),
    ],
  );
}

class ErrorMessage extends StatelessWidget {
  const ErrorMessage({super.key,required this.message,required this.retry});
  final String message;
  final VoidCallback retry;
  @override Widget build(BuildContext context) => Center(child: Padding(
    padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.wifi_off,size:36,color:uehTeal),
      const SizedBox(height:12),Text(message,textAlign:TextAlign.center),
      const SizedBox(height:12),FilledButton(onPressed:retry,child:const Text('Thử lại')),
    ])));
}

Widget sdgIcons(List<int> values,{double size=34}) => values.isEmpty?const SizedBox.shrink():Padding(
  padding:const EdgeInsets.only(top:12,bottom:4),child:Wrap(spacing:6,runSpacing:6,children:[
    for(final id in values) Image.asset('assets/img/sdg/sdg-$id.png',height:size,width:size,
      errorBuilder:(_,_,_)=>const SizedBox.shrink()),
  ]));

class NetworkPicture extends StatelessWidget {
  const NetworkPicture({super.key,required this.url,this.height=180});
  final String? url;
  final double height;
  @override Widget build(BuildContext context) => SizedBox(height:height,width:double.infinity,
    child:url==null ? const ColoredBox(color:Color(0xFFF4F4F4),child:Center(child:Icon(Icons.image_outlined,color:uehTeal))) :
    Image.network(url!,fit:BoxFit.cover,loadingBuilder:(context,child,progress)=>progress==null ? child :
      const ColoredBox(color:Color(0xFFF4F4F4),child:Center(child:CircularProgressIndicator())),
      errorBuilder:(_,_,_)=>const ColoredBox(color:Color(0xFFF4F4F4),child:Center(child:Icon(Icons.image_outlined,color:uehTeal)))));
}
