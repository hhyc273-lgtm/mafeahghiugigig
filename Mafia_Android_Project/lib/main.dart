import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'game_api.dart';
import 'room_screen.dart';
import 'joker_logo.dart';
import 'app_updater.dart';
import 'audio_manager.dart';

const forest = Color(0xFF050505);
const panel = Color(0xFF151515);
const gold = Color(0xFFFFC928);
const paleGold = Color(0xFFFFE36E);
const muted = Color(0xFFFFD84A);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MafiaApp());
}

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
        appBarTheme: const AppBarTheme(
          backgroundColor: forest,
          foregroundColor: paleGold,
          elevation: 0,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF101010),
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
      home: const BootstrapScreen(),
    );
  }
}

class BootstrapScreen extends StatefulWidget {
  const BootstrapScreen({super.key});

  @override
  State<BootstrapScreen> createState() => _BootstrapScreenState();
}

class _BootstrapScreenState extends State<BootstrapScreen> {
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (mounted) setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Firebase.initializeApp();
      await MafiaAudio.instance.initialize();
      await MafiaAudio.instance.setScene('day');
      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }
      if (mounted) {
        setState(() => _loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) showUpdateIfAvailable(context);
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator(color: gold)),
      );
    }
    if (_error != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off, color: gold, size: 54),
                  const SizedBox(height: 18),
                  const Text(
                    'تعذر تشغيل خدمات اللعبة',
                    style: TextStyle(
                      color: paleGold,
                      fontSize: 21,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 18),
                  ElevatedButton(
                    onPressed: _initialize,
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return const HomeScreen();
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  List<dynamic> _rooms = [];
  bool _busy = false;
  bool _loadingRooms = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value), backgroundColor: panel),
    );
  }

  String? _validName() {
    final name = _nameController.text.trim();
    if (name.length < 2 || name.length > 20) {
      _message('يجب أن يكون الاسم بين حرفين و20 حرفاً.');
      return null;
    }
    return name;
  }

  Future<void> _createRoom() async {
    final name = _validName();
    if (name == null || _busy) return;
    setState(() => _busy = true);
    try {
      final result = await MafiaApi.createRoom(name);
      final state = Map<String, dynamic>.from(result['state'] as Map);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RoomScreen(
            roomCode: result['code'].toString(),
            initialState: state,
          ),
        ),
      );
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinRoom([String? selectedCode]) async {
    final name = _validName();
    if (name == null || _busy) return;
    final code = (selectedCode ?? _codeController.text)
        .trim()
        .toUpperCase();
    if (!RegExp(r'^[A-Z0-9]{6}$').hasMatch(code)) {
      _message('أدخل رمز غرفة صحيحاً من 6 خانات.');
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await MafiaApi.joinRoom(code, name);
      final state = Map<String, dynamic>.from(result['state'] as Map);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RoomScreen(
            roomCode: code,
            initialState: state,
          ),
        ),
      );
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _loadRooms() async {
    setState(() => _loadingRooms = true);
    try {
      final rooms = await MafiaApi.listRooms();
      if (mounted) setState(() => _rooms = rooms);
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loadingRooms = false);
    }
  }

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
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: MafiaAudio.instance.enabled,
                        builder: (context, enabled, _) => IconButton(
                          tooltip: enabled ? 'إيقاف الصوت' : 'تشغيل الصوت',
                          onPressed: MafiaAudio.instance.toggle,
                          icon: Icon(enabled ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                              color: gold, size: 28),
                        ),
                      ),
                    ),
                    const Text(
                      'MAFIA',
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        color: paleGold,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 7,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Center(
                      child: const JokerLogo(size: 190),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'الثقة سلاحك... والشك نجاتك',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, fontSize: 15),
                    ),
                    const SizedBox(height: 28),
                    _card(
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
                          const SizedBox(height: 18),
                          const Text('اسم اللاعب',
                              style: TextStyle(color: paleGold)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _nameController,
                            maxLength: 20,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(
                              hintText: 'اكتب اسماً من حرفين إلى 20',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 56,
                            child: ElevatedButton.icon(
                              onPressed: _busy ? null : _createRoom,
                              icon: const Icon(Icons.add_circle_outline,
                                  color: forest),
                              label: const Text(
                                'إنشاء غرفة جديدة',
                                style: TextStyle(
                                  color: forest,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: gold),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('أو أدخل رمز الغرفة',
                              style: TextStyle(color: paleGold)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _codeController,
                            maxLength: 6,
                            textCapitalization: TextCapitalization.characters,
                            textAlign: TextAlign.center,
                            decoration: const InputDecoration(
                              hintText: 'ABC123',
                              counterText: '',
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _joinRoom(),
                            icon: const Icon(Icons.meeting_room_outlined),
                            label: const Text('الانضمام إلى غرفة'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: paleGold,
                              side: const BorderSide(color: gold),
                              minimumSize: const Size(double.infinity, 52),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: _loadingRooms ? null : _loadRooms,
                      icon: const Icon(Icons.refresh),
                      label: Text(_loadingRooms
                          ? 'جارٍ تحديث الغرف...'
                          : 'عرض الغرف المتاحة'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: paleGold,
                        side: const BorderSide(color: gold),
                      ),
                    ),
                    if (_rooms.isNotEmpty)
                      _card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'الغرف المتاحة',
                              style: TextStyle(
                                color: paleGold,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                            ..._rooms.map((room) {
                              final item = Map<String, dynamic>.from(room as Map);
                              return ListTile(
                                title: Text('غرفة ' + item['code'].toString()),
                                subtitle: Text(
                                  (item['playerCount'] ?? 0).toString() +
                                      ' لاعب • ' +
                                      (item['status'] == 'playing'
                                          ? 'بدأت اللعبة'
                                          : 'بانتظار اللاعبين'),
                                ),
                                trailing: const Icon(Icons.chevron_left,
                                    color: gold),
                                onTap: item['status'] == 'waiting'
                                    ? () => _joinRoom(item['code'].toString())
                                    : null,
                              );
                            }),
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),
                    const Text(
                      'اجتمعوا حول الطاولة، واتركوا الهواتف تدير الأسرار والتصويت.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: muted, height: 1.5),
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

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: gold.withOpacity(.24)),
      ),
      child: child,
    );
  }
}
