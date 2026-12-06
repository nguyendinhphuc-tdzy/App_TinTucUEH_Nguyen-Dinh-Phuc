import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../models/ueh_models.dart';
import '../services/ueh_api.dart';
import 'app_drawer.dart';
import 'common_ui.dart';
import 'login_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, this.next, this.hasSession, this.loadStudent, this.login});

  /// Route mở tiếp sau khi đăng nhập, ví dụ /attendance.
  final String? next;

  /// Optional loaders for widget tests; use the live API in production.
  final Future<bool> Function()? hasSession;
  final Future<StudentInfo> Function()? loadStudent;
  final Future<void> Function(String mssv,String password)? login;

  @override State<AccountScreen> createState()=>_AccountScreenState();
}
class _AccountScreenState extends State<AccountScreen>{
  StudentInfo? _student;
  bool _loading=true,_needLogin=false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if(!_loading) setState((){_loading=true;_error=null;});
    try {
      final session=await (widget.hasSession?.call() ?? UehApi.instance.hasSession());
      if(!session){_showLogin();return;}
      final student=await (widget.loadStudent?.call() ?? UehApi.instance.getStudent());
      if(mounted) setState((){_student=student;_needLogin=false;_loading=false;});
    } on SessionExpiredException {_showLogin();}
    catch(e){if(mounted)setState((){_error='$e';_loading=false;});}
  }

  void _showLogin(){
    if(mounted) setState((){_student=null;_needLogin=true;_loading=false;});
  }

  void _afterLogin(){
    final next=widget.next;
    if(next!=null && next.startsWith('/')) {context.go(next);} else {_load();}
  }

  Future<void> _logout() async {
    try {
      await UehApi.instance.logout();
      _showLogin();
    } catch (_) {
      if(mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text(
          'Không thể xóa phiên đã lưu trên thiết bị. Vui lòng thử đăng xuất lại.')));
      }
    }
  }

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar('Tài khoản',actions:[
      if(_student!=null) IconButton(tooltip:'Đăng xuất',icon:const Icon(Icons.logout,size:26),onPressed:_logout),
    ]),
    drawer:const AppDrawer(),
    body:SafeArea(child:_body()),
    bottomNavigationBar:const UehBottomNav(index:3),
  );

  Widget _body(){
    if(_loading) return const Center(child:CircularProgressIndicator());
    if(_needLogin) return LoginForm(onLoggedIn:_afterLogin,login:widget.login);
    if(_error!=null||_student==null) return ErrorMessage(message:_error??'Chưa tải được thông tin sinh viên.',retry:_load);
    return RefreshIndicator(onRefresh:_load,child:LayoutBuilder(builder:(context,constraints){
      final width=math.min(constraints.maxWidth,480.0);
      return ListView(physics:const AlwaysScrollableScrollPhysics(),children:[
        Center(child:SizedBox(width:width,child:StudentCard(student:_student!,scale:width/393))),
      ]);
    }));
  }
}

/// Thẻ sinh viên; kích thước tỷ lệ theo bề rộng mẫu 393dp.
class StudentCard extends StatelessWidget {
  const StudentCard({super.key,required this.student,this.scale=1});
  final StudentInfo student;
  final double scale;

  @override Widget build(BuildContext context) {
    final s=student;
    return Padding(padding:EdgeInsets.fromLTRB(12*scale,0,12*scale,16*scale),child:Stack(children:[
      Align(alignment:Alignment.topCenter,child:Container(width:196*scale,height:196*scale,
        decoration:const BoxDecoration(shape:BoxShape.circle,color:Color(0xFFE1EFF0)))),
      // Thẻ phủ lên phần viền nhạt nằm dưới mép trên của thẻ.
      Padding(padding:EdgeInsets.only(top:112*scale),child:Container(width:double.infinity,
        padding:EdgeInsets.fromLTRB(14*scale,76*scale,14*scale,20*scale),
        decoration:BoxDecoration(borderRadius:BorderRadius.circular(16*scale),
          gradient:const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,
            colors:[uehTeal,uehTealDark])),
        child:DefaultTextStyle(style:TextStyle(color:Colors.white,fontSize:16*scale),
          child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            Text('SINH VIÊN',textAlign:TextAlign.center,style:TextStyle(fontSize:13*scale,letterSpacing:1.5)),
            SizedBox(height:10*scale),
            Text(s.name,textAlign:TextAlign.center,style:TextStyle(fontSize:20*scale,fontWeight:FontWeight.w700)),
            SizedBox(height:8*scale),
            Text('MSSV: ${s.mssv}',textAlign:TextAlign.center),
            SizedBox(height:26*scale),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(child:_field('NGÀY SINH',s.birthDateText)),SizedBox(width:14*scale),
              Expanded(child:_field('GIỚI TÍNH',s.isMale?'Nam':'Nữ')),
            ]),
            SizedBox(height:28*scale),
            Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              Expanded(child:_field('KHOÁ',s.cohort)),SizedBox(width:14*scale),
              Expanded(child:_field('NƠI SINH',s.birthPlace)),
            ]),
            SizedBox(height:28*scale),
            _field('HỆ ĐẠI HỌC - NIÊN HỌC','${_display(s.program)}\n-Niên học: ${_display(s.schoolYear)}'),
            SizedBox(height:22*scale),
            Row(crossAxisAlignment:CrossAxisAlignment.end,mainAxisAlignment:MainAxisAlignment.spaceBetween,
              children:[_universityLogo(),_studentQr()]),
          ])))),
      Align(alignment:Alignment.topCenter,child:Padding(padding:EdgeInsets.only(top:8*scale),child:_portrait())),
    ]));
  }

  static String _display(String value)=>value.trim().isEmpty?'Chưa cập nhật':value;

  Widget _field(String label,String value)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(fontSize:10*scale,color:const Color(0xFFD7E8EA))),
    SizedBox(height:12*scale),
    Text(_display(value),style:TextStyle(fontSize:16*scale,height:1.4,fontWeight:FontWeight.w700)),
  ]);

  // Logo gốc chữ xanh; tô trắng phần "UEH" và giữ cam phần "UNIVERSITY".
  Widget _universityLogo()=>ShaderMask(blendMode:BlendMode.srcIn,
    shaderCallback:(bounds)=>const LinearGradient(begin:Alignment.topCenter,end:Alignment.bottomCenter,
      colors:[Colors.white,Colors.white,uehOrange,uehOrange],stops:[0,.72,.72,1]).createShader(bounds),
    child:Image.asset('assets/img/logo-primary.png',width:102*scale,semanticLabel:'UEH University'));

  Widget _portrait()=>SizedBox.square(dimension:176*scale,child:DecoratedBox(
    decoration:const BoxDecoration(shape:BoxShape.circle,color:Colors.white,
      boxShadow:[BoxShadow(color:Colors.black26,blurRadius:8,offset:Offset(0,4))]),
    child:Padding(padding:EdgeInsets.all(3*scale),child:ClipOval(child:SizedBox.expand(
      child:!_validAvatar?_placeholder():Image.network(student.avatarUrl,fit:BoxFit.cover,
        semanticLabel:'Ảnh sinh viên ${student.name}',errorBuilder:(_,_,_)=>_placeholder()))))));

  bool get _validAvatar {
    final url=Uri.tryParse(student.avatarUrl);
    return url!=null && url.hasAuthority && (url.scheme=='https' || url.scheme=='http');
  }

  Widget _placeholder()=>Center(child:Icon(Icons.person,size:96*scale,color:uehTeal));

  Widget _studentQr()=>Container(width:94*scale,height:94*scale,clipBehavior:Clip.antiAlias,
    decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(5*scale),
      boxShadow:const [BoxShadow(color:Colors.black26,blurRadius:6,offset:Offset(0,4))]),
    child:student.mssv.isEmpty
      ? const Center(child:Text('Chưa có mã số sinh viên',textAlign:TextAlign.center,
          style:TextStyle(color:uehTeal,fontSize:12)))
      // Nút semantics riêng để trình đọc màn hình đọc đúng nhãn mã QR.
      : Semantics(label:'Mã QR sinh viên ${student.mssv}',container:true,image:true,excludeSemantics:true,
          child:QrImageView(data:student.mssv,padding:EdgeInsets.all(6*scale),backgroundColor:Colors.white,
            gapless:true)));
}
