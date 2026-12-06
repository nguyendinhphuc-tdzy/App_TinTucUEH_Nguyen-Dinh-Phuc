import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../widgets/account_screen.dart';
import '../widgets/attendance_screen.dart';
import '../widgets/home_screen.dart';
import '../widgets/notification_screen.dart';
import '../widgets/splash_screen.dart';

final GoRouter appRouter=GoRouter(initialLocation:'/splash',routes:[
  GoRoute(path:'/splash',builder:(_,_)=>const SplashScreen()),
  // Form đăng nhập nằm trong tab Tài khoản; giữ /login cho các chỗ báo hết phiên.
  GoRoute(path:'/login',redirect:(_,_)=>'/account'),
  GoRoute(path:'/home',builder:(_,_)=>const HomeScreen()),
  GoRoute(path:'/attendance',builder:(_,_)=>const AttendanceScreen()),
  GoRoute(path:'/account',builder:(_,state)=>AccountScreen(next:state.uri.queryParameters['next'])),
  GoRoute(path:'/notifications',builder:(_,_)=>const NotificationScreen()),
],errorBuilder:(_,state)=>Scaffold(body:Center(child:Text('Không tìm thấy trang ${state.uri}'))));
