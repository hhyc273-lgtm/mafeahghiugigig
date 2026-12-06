import 'dart:math';
import 'package:flutter/material.dart';

void main() => runApp(const MafiaApp());

const forest = Color(0xFF071A12);
const panel = Color(0xFF10291D);
const gold = Color(0xFFE5B84B);
const paleGold = Color(0xFFF3D88D);

class MafiaApp extends StatelessWidget {
  const MafiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'مافيا',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: forest,
        colorScheme: ColorScheme.fromSeed(seedColor: gold, brightness: Brightness.dark),
        fontFamily: 'Roboto',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF183326),
          hintStyle: const TextStyle(color: Colors.white54),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.white12)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: gold, width: 1.5)),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final nameController = TextEditingController();

  @override
  void dispose() { nameController.dispose(); super.dispose(); }

  void createRoom() {
    final name = nameController.text.trim();
    if (name.isEmpty) { _message('اكتب اسمك أولاً'); return; }
    final code = List.generate(6, (_) => Random().nextInt(10)).join();
    Navigator.push(context, MaterialPageRoute(builder: (_) => LobbyScreen(playerName: name, roomCode: code, isHost: true)));
  }

  void joinRoom() {
    final name = nameController.text.trim();
    if (name.isEmpty) { _message('اكتب اسمك أولاً'); return; }
    Navigator.push(context, MaterialPageRoute(builder: (_) => JoinScreen(playerName: name)));
  }

  void _message(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value), behavior: SnackBarBehavior.floating));

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  children: [
                    Align(alignment: Alignment.centerLeft, child: IconButton(onPressed: () => _message('الإعدادات ستضاف في مرحلة لاحقة'), icon: const Icon(Icons.settings_outlined, color: paleGold))),
                    const SizedBox(height: 2),
                    Container(
                      width: 190, height: 190,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), boxShadow: [BoxShadow(color: gold.withOpacity(.13), blurRadius: 35)]),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset('assets/mafia_joker_logo.png', fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 14),
                    const Text('مافيا', style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, color: paleGold, letterSpacing: 1)),
                    const SizedBox(height: 7),
                    const Text('ثق بمن تشاء... لكن لا تثق بالجميع', style: TextStyle(color: Colors.white70, fontSize: 15)),
                    const SizedBox(height: 34),
                    _sectionLabel('اسم اللاعب'),
                    TextField(controller: nameController, textInputAction: TextInputAction.done, maxLength: 18, textAlign: TextAlign.center, decoration: const InputDecoration(hintText: 'اكتب الاسم الذي سيظهر لأصدقائك', counterText: '')),
                    const SizedBox(height: 22),
                    GoldButton(label: 'إنشاء غرفة جديدة', icon: Icons.add_circle_outline, onTap: createRoom),
                    const SizedBox(height: 13),
                    OutlinedButton.icon(
                      onPressed: joinRoom,
                      icon: const Icon(Icons.meeting_room_outlined),
                      label: const Text('الانضمام إلى غرفة'),
                      style: OutlinedButton.styleFrom(foregroundColor: paleGold, minimumSize: const Size(double.infinity, 58), side: const BorderSide(color: gold, width: 1.2), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)), textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(height: 32),
                    Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: gold.withOpacity(.25))), child: const Row(children: [Icon(Icons.groups_2_outlined, color: gold, size: 30), SizedBox(width: 12), Expanded(child: Text('اجتمعوا حول الطاولة، واتركوا الهواتف تدير الأسرار والتصويت.', style: TextStyle(color: Colors.white70, height: 1.5))) ])),
                    const SizedBox(height: 18),
                    const Text('نسخة أولية للواجهة — الاتصال الأونلاين قيد التطوير', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _sectionLabel(String value) => Align(alignment: Alignment.centerRight, child: Padding(padding: const EdgeInsets.only(bottom: 9), child: Text(value, style: const TextStyle(color: paleGold, fontWeight: FontWeight.bold))));

class GoldButton extends StatelessWidget {
  const GoldButton({super.key, required this.label, required this.icon, required this.onTap});
  final String label; final IconData icon; final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => SizedBox(width: double.infinity, height: 58, child: ElevatedButton.icon(onPressed: onTap, icon: Icon(icon, color: forest), label: Text(label, style: const TextStyle(color: forest, fontWeight: FontWeight.w900, fontSize: 17)), style: ElevatedButton.styleFrom(backgroundColor: gold, elevation: 3, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17))));
}

class JoinScreen extends StatefulWidget {
  const JoinScreen({super.key, required this.playerName});
  final String playerName;
  @override
  State<JoinScreen> createState() => _JoinScreenState();
}
class _JoinScreenState extends State<JoinScreen> {
  final codeController = TextEditingController();
  @override
  void dispose() { codeController.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('الانضمام إلى غرفة'), backgroundColor: forest), body: Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SizedBox(height: 30), const Icon(Icons.vpn_key_outlined, color: gold, size: 64), const SizedBox(height: 24), const Text('أدخل رمز الغرفة', textAlign: TextAlign.center, style: TextStyle(fontSize: 23, fontWeight: FontWeight.bold, color: paleGold)), const SizedBox(height: 18), TextField(controller: codeController, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center, style: const TextStyle(fontSize: 25, letterSpacing: 8), decoration: const InputDecoration(hintText: '••••••', counterText: '')), const SizedBox(height: 18), GoldButton(label: 'دخول الغرفة', icon: Icons.login, onTap: () { ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ربط الغرف بالخادم سيُفعّل في المرحلة التالية'))); })]))));
}

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({super.key, required this.playerName, required this.roomCode, required this.isHost});
  final String playerName; final String roomCode; final bool isHost;
  @override
  Widget build(BuildContext context) => Directionality(textDirection: TextDirection.rtl, child: Scaffold(appBar: AppBar(title: const Text('غرفة الانتظار'), backgroundColor: forest), body: Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const SizedBox(height: 20), const Icon(Icons.groups_2_outlined, color: gold, size: 68), const SizedBox(height: 14), const Text('غرفتك جاهزة', textAlign: TextAlign.center, style: TextStyle(color: paleGold, fontSize: 25, fontWeight: FontWeight.bold)), const SizedBox(height: 22), Container(padding: const EdgeInsets.all(20), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gold.withOpacity(.35))), child: Column(children: [const Text('رمز الغرفة', style: TextStyle(color: Colors.white60)), const SizedBox(height: 8), SelectableText(roomCode, style: const TextStyle(color: gold, fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 8)), const SizedBox(height: 10), const Text('شارك الرمز مع أصدقائك', style: TextStyle(color: Colors.white70))])), const SizedBox(height: 22), const Text('اللاعبون', style: TextStyle(color: paleGold, fontWeight: FontWeight.bold, fontSize: 18)), const SizedBox(height: 10), _playerTile(playerName, 'أنت', true), const SizedBox(height: 8), const Center(child: Text('بانتظار انضمام بقية اللاعبين...', style: TextStyle(color: Colors.white54))), const Spacer(), const Text('يلزم وجود 4 لاعبين على الأقل لبدء الجولة.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60)), const SizedBox(height: 14), GoldButton(label: 'بدء اللعبة', icon: Icons.play_arrow_rounded, onTap: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بدء اللعبة الفعلي يحتاج ربط الغرفة بالخادم وإكمال اللاعبين')))), const SizedBox(height: 10), TextButton(onPressed: () => Navigator.pop(context), child: const Text('مغادرة الغرفة', style: TextStyle(color: Colors.white60))) ]))));
}

Widget _playerTile(String name, String detail, bool online) => Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)), child: Row(children: [const CircleAvatar(backgroundColor: Color(0xFF284B37), child: Icon(Icons.person, color: paleGold)), const SizedBox(width: 12), Expanded(child: Text(name, style: const TextStyle(fontWeight: FontWeight.bold))), Text(detail, style: const TextStyle(color: Colors.white54)), const SizedBox(width: 8), Icon(Icons.circle, color: online ? Colors.greenAccent : Colors.white24, size: 9)]));
