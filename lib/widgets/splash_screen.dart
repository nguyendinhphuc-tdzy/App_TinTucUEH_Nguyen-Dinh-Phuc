import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'common_ui.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  static const displayDuration=Duration(seconds:2);
  @override State<SplashScreen> createState()=>_SplashScreenState();
}
class _SplashScreenState extends State<SplashScreen>{
  Timer? _timer;
  // Tin tức không cần đăng nhập; tab Tài khoản/Điểm danh tự yêu cầu đăng nhập.
  @override void initState(){super.initState();
    _timer=Timer(SplashScreen.displayDuration,(){if(mounted)context.go('/home');});}
  @override void dispose(){_timer?.cancel();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(backgroundColor:uehTeal,body:SizedBox.expand(
    child:Image.asset('assets/img/ueh_splash.png',fit:BoxFit.cover,semanticLabel:'UEH - Kỷ niệm 50 năm',
      errorBuilder:(_,_,_)=>const Center(child:Text('UEH STUDENT',style:TextStyle(color:Colors.white,fontSize:28))))));
}
