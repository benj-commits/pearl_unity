import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_providers.dart';

class DeviceSessionsScreen extends ConsumerStatefulWidget {
 const DeviceSessionsScreen({super.key});
 @override ConsumerState<DeviceSessionsScreen> createState()=>_DeviceSessionsScreenState();
}
class _DeviceSessionsScreenState extends ConsumerState<DeviceSessionsScreen> {
 late Future<List<Map<String,dynamic>>> _sessions;
 bool _busy=false;
 @override void initState(){super.initState(); _sessions=_load();}
 Future<List<Map<String,dynamic>>> _load()=>ref.read(authRepositoryProvider).listDeviceSessions();
 Future<void> _revokeOthers() async {
  setState(()=>_busy=true);
  try { final count=await ref.read(authRepositoryProvider).revokeOtherDeviceSessions();
   if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Blocked $count other Pearl Unity session(s). Their Supabase refresh sessions are not revoked by this action.')));
   setState(()=>_sessions=_load());
  } catch (_) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not update device sessions.'))); }
  finally {if(mounted)setState(()=>_busy=false);}
 }
 @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Device sessions')),body:ListView(padding:const EdgeInsets.all(16),children:[
 const Text('Review individual sign-in sessions. Two sign-ins on the same installation can appear separately. Blocking a session denies protected database and fresh Storage API requests. It does not revoke that session's Supabase refresh token. Existing Realtime channel authorization and signed media URLs can remain usable until reauthorization or expiry.'),
 const SizedBox(height:12),
 FutureBuilder<List<Map<String,dynamic>>>(future:_sessions,builder:(context,snapshot){if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator()); if(snapshot.hasError)return const Text('Unable to load sessions. Apply migration 0012 and try again.'); final items=snapshot.data??[]; if(items.isEmpty)return const Text('No registered sessions yet.'); return Column(children:items.map((s)=>Card(child:ListTile(leading:const Icon(Icons.devices),title:Text('${s['device_label']??'Pearl device'}${s['is_current']==true?' (This session)':''}'),subtitle:Text('${s['platform']} • Last active ${s['last_seen_at']}'),trailing:Text(s['is_revoked']==true?'Revoked':s['is_current']==true?'Current':'Active'))).toList());}),
 const SizedBox(height:16), FilledButton.icon(onPressed:_busy?null:_revokeOthers,icon:const Icon(Icons.phonelink_erase),label:Text(_busy?'Working…':'Mark other sessions revoked')),
 ]));
}
