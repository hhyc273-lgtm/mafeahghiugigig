import 'dart:math';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp();

    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  } catch (e) {
    debugPrint('Firebase Error: $e');
  }

  runApp(const MafiaApp());
}

const forest = Color(0xFF101B15);
const panel = Color(0xFF26392C);
const gold = Color(0xFFB8954A);
const paleGold = Color(0xFFE8D6A6);
const muted = Color(0xFFC3C5B9);

class MafiaApp extends StatelessWidget {
  const MafiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'MAFIA',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: forest,
        colorScheme: ColorScheme.fromSeed(
          seedColor: gold,
          brightness: Brightness.dark,
        ),
        fontFamily: 'Roboto',
        appBarTheme: const AppBarTheme(
          backgroundColor: forest,
          foregroundColor: paleGold,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1B2B21),
          hintStyle: const TextStyle(color: Colors.white54),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: gold, width: 1.5),
          ),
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
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        behavior: SnackBarBehavior.floating,
        backgroundColor: panel,
      ),
    );
  }

  void createRoom() {
    final name = nameController.text.trim();

    if (name.isEmpty) {
      _message('اكتب اسمك أولاً');
      return;
    }

    final code = List.generate(6, (_) => Random().nextInt(10)).join();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LobbyScreen(
          playerName: name,
          roomCode: code,
          isHost: true,
        ),
      ),
    );
  }

  void joinRoom() {
    final name = nameController.text.trim();

    if (name.isEmpty) {
      _message('اكتب اسمك أولاً');
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => JoinScreen(playerName: name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'MAFIA',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: paleGold,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                          ),
                        ),
                        IconButton(
                          onPressed: () => _message(
                            'الإعدادات ستضاف في مرحلة لاحقة',
                          ),
                          icon: const Icon(
                            Icons.menu_rounded,
                            color: paleGold,
                            size: 27,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: 218,
                      height: 218,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [
                          BoxShadow(
                            color: gold.withOpacity(.16),
                            blurRadius: 38,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/mafia_joker_logo.png',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.theater_comedy_outlined,
                          size: 120,
                          color: paleGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'MAFIA',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        color: paleGold,
                        letterSpacing: 7,
                      ),
                    ),
                    const SizedBox(height: 9),
                    const Text(
                      'الثقة سلاحك... والشك نجاتك',
                      style: TextStyle(color: muted, fontSize: 15),
                    ),
                    const SizedBox(height: 34),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(19),
                      decoration: BoxDecoration(
                        color: panel,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: gold.withOpacity(.24)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'ابدأ اللعب',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: paleGold,
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 19),
                          const Text(
                            'اسم اللاعب',
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              color: paleGold,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 9),
                          TextField(
                            controller: nameController,
                            textInputAction: TextInputAction.done,
                            maxLength: 18,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(
                              hintText: 'اكتب الاسم الذي سيظهر لأصدقائك',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 18),
                          GoldButton(
                            label: 'إنشاء غرفة جديدة',
                            icon: Icons.add_circle_outline,
                            onTap: createRoom,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: joinRoom,
                            icon: const Icon(
                              Icons.meeting_room_outlined,
                            ),
                            label: const Text('الانضمام إلى غرفة'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: paleGold,
                              minimumSize: const Size(
                                double.infinity,
                                58,
                              ),
                              side: const BorderSide(
                                color: gold,
                                width: 1.2,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF17271D),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: gold.withOpacity(.18),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.groups_2_outlined,
                            color: gold,
                            size: 31,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'اجتمعوا حول الطاولة، واتركوا الهواتف تدير الأسرار والتصويت.',
                              style: TextStyle(
                                color: muted,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 26,
                      runSpacing: 10,
                      children: [
                        _footerItem(
                          'قواعد اللعبة',
                          Icons.menu_book_outlined,
                          () => _message(
                            'قواعد اللعبة ستضاف في مرحلة لاحقة',
                          ),
                        ),
                        _footerItem(
                          'الإعدادات',
                          Icons.settings_outlined,
                          () => _message(
                            'الإعدادات ستضاف في مرحلة لاحقة',
                          ),
                        ),
                        _footerItem(
                          'حول اللعبة',
                          Icons.info_outline,
                          () => _message(
                            'معلومات اللعبة ستضاف لاحقاً',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'نسخة أولية للواجهة — الاتصال الأونلاين قيد التطوير',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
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
Widget _footerItem(String label, IconData icon, VoidCallback onTap) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 3),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: muted),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(color: muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class GoldButton extends StatelessWidget {
  const GoldButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, color: forest),
        label: Text(
          label,
          style: const TextStyle(
            color: forest,
            fontWeight: FontWeight.w900,
            fontSize: 17,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: gold,
          elevation: 3,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
        ),
      ),
    );
  }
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
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('الانضمام إلى غرفة')),
        body: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 30),
              const Icon(
                Icons.vpn_key_outlined,
                color: gold,
                size: 64,
              ),
              const SizedBox(height: 24),
              const Text(
                'أدخل رمز الغرفة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: paleGold,
                ),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 25,
                  letterSpacing: 8,
                ),
                decoration: const InputDecoration(
                  hintText: '••••••',
                  counterText: '',
                ),
              ),
              const SizedBox(height: 18),
              GoldButton(
                label: 'دخول الغرفة',
                icon: Icons.login,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'ربط الغرف بالخادم سيُفعّل في المرحلة التالية',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LobbyScreen extends StatelessWidget {
  const LobbyScreen({
    super.key,
    required this.playerName,
    required this.roomCode,
    required this.isHost,
  });

  final String playerName;
  final String roomCode;
  final bool isHost;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('غرفة الانتظار')),
        body: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 20),
              const Icon(
                Icons.groups_2_outlined,
                color: gold,
                size: 68,
              ),
              const SizedBox(height: 14),
              const Text(
                'غرفتك جاهزة',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: paleGold,
                  fontSize: 25,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: panel,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: gold.withOpacity(.35),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'رمز الغرفة',
                      style: TextStyle(color: Colors.white60),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      roomCode,
                      style: const TextStyle(
                        color: gold,
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 8,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'شارك الرمز مع أصدقائك',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const Text(
                'اللاعبون',
                style: TextStyle(
                  color: paleGold,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 10),
              _playerTile(playerName, 'أنت', true),
              const SizedBox(height: 8),
              const Center(
                child: Text(
                  'بانتظار انضمام بقية اللاعبين...',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
              const Spacer(),
              const Text(
                'يلزم وجود 4 لاعبين على الأقل لبدء الجولة.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 14),
              GoldButton(
                label: 'بدء اللعبة',
                icon: Icons.play_arrow_rounded,
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'بدء اللعبة الفعلي يحتاج ربط الغرفة بالخادم وإكمال اللاعبين',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'مغادرة الغرفة',
                  style: TextStyle(color: Colors.white60),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _playerTile(String name, String detail, bool online) {
  return Container(
    padding: const EdgeInsets.symmetric(
      horizontal: 14,
      vertical: 12,
    ),
    decoration: BoxDecoration(
      color: panel,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const CircleAvatar(
          backgroundColor: Color(0xFF284B37),
          child: Icon(Icons.person, color: paleGold),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            name,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Text(
          detail,
          style: const TextStyle(color: Colors.white54),
        ),
        const SizedBox(width: 8),
        Icon(
          Icons.circle,
          color: online ? Colors.greenAccent : Colors.white24,
          size: 9,
        ),
      ],
    ),
  );
}
