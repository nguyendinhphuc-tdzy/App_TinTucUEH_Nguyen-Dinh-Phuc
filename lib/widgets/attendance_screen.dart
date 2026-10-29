import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/ueh_models.dart';
import '../services/ueh_api.dart';
import 'app_drawer.dart';
import 'common_ui.dart';

final _codePattern=RegExp(r'^[A-Z0-9]{6}$');
const _loginForAttendance='/account?next=/attendance';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});
  @override State<AttendanceScreen> createState()=>_AttendanceScreenState();
}
class _AttendanceScreenState extends State<AttendanceScreen>{
  final _code=TextEditingController();
  final _codeFocus=FocusNode();
  bool _working=false;
  AttendanceResult? _result;
  String? _error;

  @override void initState(){super.initState();_requireLogin();}
  @override void dispose(){_code.dispose();_codeFocus.dispose();super.dispose();}

  // Điểm danh cần phiên đăng nhập: chuyển sang tab Tài khoản rồi quay lại.
  Future<void> _requireLogin() async {
    if(!await UehApi.instance.hasSession() && mounted) context.go(_loginForAttendance);
  }

  Future<void> _scan() async {
    final result=await Navigator.of(context).push<String>(MaterialPageRoute(builder:(_)=>const _CodeScanner()));
    if(result==null || !mounted)return;
    setState((){_code.text=result;_result=null;_error=null;});
    _message('Đã đọc mã. Nhấn Điểm danh để xác nhận.');
  }
  Future<Position> _location() async {
    if(!await Geolocator.isLocationServiceEnabled()){
      throw UehApiException('Bật GPS/Dịch vụ vị trí để điểm danh.',status:400);
    }
    var permission=await Geolocator.checkPermission();
    if(permission==LocationPermission.denied)permission=await Geolocator.requestPermission();
    if(permission==LocationPermission.deniedForever || permission==LocationPermission.denied){
      throw UehApiException('Cần cấp quyền Vị trí cho ứng dụng.',status:403);
    }
    return Geolocator.getCurrentPosition(locationSettings:const LocationSettings(
      accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:18)));
  }
  Future<void> _submit() async {
    if(_working)return;
    final code=_code.text.trim().toUpperCase();
    if(!_codePattern.hasMatch(code)){
      _codeFocus.requestFocus();
      _message('Mã điểm danh gồm 6 chữ cái hoặc chữ số.');return;
    }
    _codeFocus.unfocus();
    setState((){_working=true;_error=null;_result=null;});
    try {
      late AttendanceResult result;
      try {result=await UehApi.instance.attendance(code);}
      on UehApiException catch(e){
        // Chỉ lấy GPS khi API báo đợt điểm danh yêu cầu vị trí.
        final msg=e.message.toLowerCase();
        if(e.status!=400 || !(msg.contains('vị trí') || msg.contains('latitude')))rethrow;
        final p=await _location();
        result=await UehApi.instance.attendance(code,latitude:p.latitude,longitude:p.longitude);
      }
      if(mounted)setState(()=>_result=result);
    } on SessionExpiredException catch(e){if(mounted){_message('$e');context.go(_loginForAttendance);}}
      on UehApiException catch(e){if(mounted)setState(()=>_error=e.message);}
      catch(_){if(mounted)setState(()=>_error='Không thể hoàn tất điểm danh. Vui lòng thử lại.');}
    finally{if(mounted)setState(()=>_working=false);}
  }
  void _message(String message)=>ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()..showSnackBar(SnackBar(content:Text(message)));

  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar('Điểm danh'),
    drawer:const AppDrawer(),
    body:SafeArea(child:ColoredBox(color:const Color(0xFFFCF8FD),child:LayoutBuilder(builder:(context,constraints){
      // Giữ tỷ lệ của mẫu trên điện thoại và giới hạn độ rộng trên tablet.
      final width=math.min(constraints.maxWidth,480.0);
      final scale=width/393;
      return SingleChildScrollView(keyboardDismissBehavior:ScrollViewKeyboardDismissBehavior.onDrag,
        child:ConstrainedBox(constraints:BoxConstraints(minHeight:constraints.maxHeight),
          child:Center(child:SizedBox(width:width,child:Padding(
            padding:EdgeInsets.only(top:40*scale,bottom:60*scale),
            child:Column(children:[
              Padding(padding:EdgeInsets.symmetric(horizontal:20*scale),child:Text(
                'Vui lòng nhập hoặc quét mã để điểm danh',textAlign:TextAlign.center,
                style:TextStyle(color:uehTeal,fontSize:17*scale,fontWeight:FontWeight.w600))),
              SizedBox(height:60*scale),
              Padding(padding:EdgeInsets.symmetric(horizontal:width*.1),child:Column(
                crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                Text('Nhập mã điểm danh',textAlign:TextAlign.center,style:TextStyle(
                  color:const Color(0xFF858285),fontSize:14*scale,fontWeight:FontWeight.w700)),
                SizedBox(height:8*scale),
                TextField(controller:_code,focusNode:_codeFocus,enabled:!_working,maxLength:6,
                  textAlign:TextAlign.center,textCapitalization:TextCapitalization.characters,
                  textInputAction:TextInputAction.done,autocorrect:false,enableSuggestions:false,
                  inputFormatters:[FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]'))],
                  onSubmitted:(_)=>_submit(),cursorColor:uehTeal,style:TextStyle(fontSize:14*scale),
                  decoration:InputDecoration(hintText:'Nhập mã ở đây',
                    hintStyle:const TextStyle(color:Color(0xFFDFDDE0)),
                    contentPadding:EdgeInsets.symmetric(vertical:14*scale),
                    enabledBorder:const UnderlineInputBorder(borderSide:BorderSide(color:Color(0xFF858285))),
                    focusedBorder:const UnderlineInputBorder(borderSide:BorderSide(color:uehTeal,width:2)))),
                SizedBox(height:36*scale),
                Text('Hoặc',textAlign:TextAlign.center,style:TextStyle(color:const Color(0xFFBDBABD),fontSize:16*scale)),
                SizedBox(height:20*scale),
                _scanButton('Quét mã QR Code',Icon(Icons.qr_code_scanner,size:25*scale),scale,onPressed:_scan),
                SizedBox(height:14*scale),
                _scanButton('Quét mã Barcode',_framedIcon(FontAwesomeIcons.barcode,scale),scale,onPressed:_scan),
                SizedBox(height:14*scale),
                _scanButton('Xác thực khuôn mặt',_framedIcon(FontAwesomeIcons.solidUser,scale),scale),
                const SizedBox(height:8),
                const Text('Xác thực khuôn mặt sẽ được hỗ trợ sau.',textAlign:TextAlign.center,
                  style:TextStyle(fontSize:12,color:Colors.grey)),
                if(_error!=null) Padding(padding:const EdgeInsets.only(top:20),child:Semantics(liveRegion:true,
                  child:Text(_error!,style:TextStyle(color:Theme.of(context).colorScheme.error)))),
                if(_result!=null) _resultBox(_result!),
                SizedBox(height:38*scale),
                ElevatedButton(onPressed:_working?null:_submit,
                  style:ElevatedButton.styleFrom(backgroundColor:uehTeal,foregroundColor:Colors.white,
                    surfaceTintColor:Colors.transparent,elevation:3,shadowColor:Colors.black38,
                    minimumSize:Size.fromHeight(48*scale),shape:const StadiumBorder(),
                    textStyle:TextStyle(fontSize:18*scale,fontWeight:FontWeight.w700,letterSpacing:1.5)),
                  child:_working?const SizedBox.square(dimension:22,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white))
                    :const Text('Điểm danh')),
              ])),
            ]))))));
    }))),
    bottomNavigationBar:const UehBottomNav(index:2),
  );

  Widget _resultBox(AttendanceResult r)=>Container(margin:const EdgeInsets.only(top:20),
    padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:const Color(0xFFE3F3EB),borderRadius:BorderRadius.circular(12)),
    child:Semantics(liveRegion:true,child:Column(children:[
      const Icon(Icons.check_circle,color:Color(0xFF167044),size:32),
      Text(r.message.isEmpty?'Điểm danh thành công.':r.message,textAlign:TextAlign.center,
        style:const TextStyle(fontWeight:FontWeight.bold)),
      if(r.sessionName.isNotEmpty) Text(r.sessionName,textAlign:TextAlign.center),
      Text('${r.name} (${r.mssv}) · Lần ${r.checkInNumber}',textAlign:TextAlign.center),
      if(r.checkedInAt!=null) Text('Thời gian: ${_time(r.checkedInAt!)}',textAlign:TextAlign.center),
      if(r.distanceMeters!=null) Text('Khoảng cách: ${r.distanceMeters!.toStringAsFixed(1)} m'),
    ])));

  static String _time(DateTime t){
    String two(int v)=>v.toString().padLeft(2,'0');
    return '${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}/${t.year}';
  }

  Widget _framedIcon(FaIconData icon,double scale)=>SizedBox.square(dimension:26*scale,
    child:Stack(alignment:Alignment.center,children:[
      Icon(Icons.crop_free_rounded,size:26*scale),FaIcon(icon,size:14*scale),
    ]));

  /// [onPressed] null: chức năng chưa có API, nút hiển thị ở trạng thái tắt.
  Widget _scanButton(String label,Widget icon,double scale,{VoidCallback? onPressed})=>OutlinedButton(
    onPressed:_working?null:onPressed,
    style:OutlinedButton.styleFrom(foregroundColor:uehTeal,backgroundColor:Colors.white,
      minimumSize:Size.fromHeight(48*scale),
      padding:EdgeInsets.symmetric(horizontal:18*scale,vertical:10*scale),
      side:const BorderSide(color:uehTeal),shape:const StadiumBorder(),
      textStyle:TextStyle(fontSize:16*scale,letterSpacing:1.5)),
    child:Stack(alignment:Alignment.center,children:[
      Align(alignment:Alignment.centerLeft,child:icon),
      Padding(padding:EdgeInsets.symmetric(horizontal:26*scale),child:Text(label,textAlign:TextAlign.center)),
    ]));
}

class _CodeScanner extends StatefulWidget {
  const _CodeScanner();
  @override State<_CodeScanner> createState()=>_CodeScannerState();
}
class _CodeScannerState extends State<_CodeScanner> with WidgetsBindingObserver {
  final _controller=MobileScannerController();
  bool _done=false,_invalid=false;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(!_controller.value.hasCameraPermission||_done)return;
    if(state==AppLifecycleState.resumed){_controller.start();}else{_controller.stop();}
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);_controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:uehAppBar('Quét mã điểm danh',showMenu:false),
    body:Stack(children:[
      MobileScanner(controller:_controller,
        errorBuilder:(context,error)=>const Center(child:Padding(padding:EdgeInsets.all(24),child:Text(
          'Không mở được camera. Hãy cấp quyền camera trong Cài đặt hoặc quay lại để nhập mã.',
          textAlign:TextAlign.center))),
        onDetect:(capture){
          if(_done)return;
          for(final barcode in capture.barcodes){
            final code=barcode.rawValue?.trim().toUpperCase();
            if(code!=null && _codePattern.hasMatch(code)){
              _done=true;_controller.stop();Navigator.of(context).pop(code);return;
            }
          }
          if(!_invalid)setState(()=>_invalid=true);
        }),
      Align(alignment:Alignment.bottomCenter,child:SafeArea(child:Container(
        margin:const EdgeInsets.all(24),padding:const EdgeInsets.all(16),
        decoration:BoxDecoration(color:Colors.black87,borderRadius:BorderRadius.circular(16)),
        child:Text(_invalid
          ? 'Mã không hợp lệ. Hãy quét mã đợt gồm 6 chữ cái hoặc chữ số.'
          : 'Đưa mã QR hoặc Barcode của đợt điểm danh vào camera.',
          style:const TextStyle(color:Colors.white),textAlign:TextAlign.center)))),
    ]),
  );
}
