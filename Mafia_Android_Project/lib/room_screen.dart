import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'game_api.dart';
import 'audio_manager.dart';

const _forest = Color(0xFF050505);
const _panel = Color(0xFF151515);
const _gold = Color(0xFFFFC928);
const _paleGold = Color(0xFFFFE36E);
const _muted = Color(0xFFFFD84A);

class RoomScreen extends StatefulWidget {
  const RoomScreen({
    super.key,
    required this.roomCode,
    required this.initialState,
  });

  final String roomCode;
  final Map<String, dynamic> initialState;

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  late Map<String, dynamic> _state;
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  final _chatController = TextEditingController();
  final List<Map<String, dynamic>> _chat = [];
  bool _connecting = true;
  bool _busy = false;
  bool _submitted = false;
  String? _connectionError;
  int _lastRound = 0;
  String _lastPhase = '';
  String _lastEventKey = '';

  @override
  void initState() {
    super.initState();
    _state = Map<String, dynamic>.from(widget.initialState);
    _lastRound = (_state['round'] as num?)?.toInt() ?? 0;
    _lastPhase = _state['phase']?.toString() ?? '';
    _lastEventKey = _eventKey(_state['lastEvent']);
    MafiaAudio.instance.setScene(_lastPhase);
    _connect();
  }

  Future<void> _connect() async {
    try {
      final channel = await MafiaApi.connect(widget.roomCode);
      _channel = channel;
      await channel.ready.timeout(const Duration(seconds: 15));
      _subscription = channel.stream.listen(
        _onSocketMessage,
        onError: (_) {
          if (mounted) {
            setState(() {
              _connecting = false;
              _connectionError = 'انقطع الاتصال بالغرفة. تحقق من الإنترنت.';
            });
          }
        },
        onDone: () {
          if (mounted) {
            setState(() {
              _connecting = false;
              _connectionError ??= 'انتهى اتصالك بالغرفة.';
            });
          }
        },
      );
      if (mounted) {
        setState(() {
          _connecting = false;
          _connectionError = null;
          _submitted = false;
        });
      }
    } catch (error) {
      _channel?.sink.close();
      _channel = null;
      if (mounted) {
        setState(() {
          _connecting = false;
          _connectionError = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _onSocketMessage(dynamic raw) {
    try {
      final data = jsonDecode(raw.toString()) as Map<String, dynamic>;
      if (data['type'] == 'state' && data['state'] is Map) {
        final next = Map<String, dynamic>.from(data['state'] as Map);
        final round = (next['round'] as num?)?.toInt() ?? 0;
        final phase = next['phase']?.toString() ?? '';
        final previousPhase = _lastPhase;
        final eventKey = _eventKey(next['lastEvent']);
        final event = next['lastEvent'] as Map?;
        if (round != _lastRound || phase != _lastPhase) {
          _submitted = false;
          _lastRound = round;
          _lastPhase = phase;
        }
        if (phase != previousPhase) MafiaAudio.instance.setScene(phase);
        if (event != null && event['type'] == 'night_kill' && eventKey != _lastEventKey) {
          MafiaAudio.instance.playNightKill();
        }
        if (phase == 'finished' && previousPhase != 'finished') {
          Future<void>.delayed(const Duration(milliseconds: 1500), () {
            if (mounted) MafiaAudio.instance.playVictory(next['winner']?.toString());
          });
        }
        _lastEventKey = eventKey;
        if (next['mafiaChat'] is List) {
          _chat
            ..clear()
            ..addAll((next['mafiaChat'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item)));
        }
        if (mounted) setState(() => _state = next);
      } else if (data['type'] == 'chat' && data['message'] is Map) {
        if (mounted) {
          setState(() {
            _chat.add(Map<String, dynamic>.from(data['message'] as Map));
            if (_chat.length > 50) _chat.removeAt(0);
          });
        }
      }
    } catch (_) {
      // Ignore malformed messages; the server remains authoritative.
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _channel?.sink.close();
    MafiaAudio.instance.setScene('day');
    _chatController.dispose();
    super.dispose();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(value), backgroundColor: _panel),
    );
  }

  Future<void> _act(String action, {String? targetId}) async {
    if (_busy || _submitted) return;
    final submittedPhase = _state['phase']?.toString() ?? '';
    final submittedRound = (_state['round'] as num?)?.toInt() ?? 0;
    setState(() => _busy = true);
    try {
      await MafiaApi.action(widget.roomCode, action, targetId: targetId);
      if (mounted) {
        setState(() {
          final currentPhase = _state['phase']?.toString() ?? '';
          final currentRound = (_state['round'] as num?)?.toInt() ?? 0;
          if (currentPhase == submittedPhase && currentRound == submittedRound) {
            _submitted = true;
          }
        });
        _message('تم إرسال قرارك.');
      }
    } catch (error) {
      _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _sendChat() {
    final text = _chatController.text.trim();
    if (text.isEmpty || _channel == null) return;
    _channel!.sink.add(jsonEncode({'type': 'chat', 'text': text}));
    _chatController.clear();
  }

  String _roleName(String? role) {
    switch (role) {
      case 'mafia': return 'مافيا';
      case 'doctor': return 'طبيب';
      case 'detective': return 'محقق';
      case 'citizen': return 'مواطن';
      default: return 'لم يبدأ توزيع الأدوار';
    }
  }

  String _phaseName(String? phase) {
    switch (phase) {
      case 'waiting': return 'انتظار اللاعبين';
      case 'night': return 'الليل';
      case 'discussion': return 'النقاش';
      case 'voting': return 'التصويت';
      case 'finished': return 'انتهت اللعبة';
      default: return 'الغرفة';
    }
  }

  List<Map<String, dynamic>> get _players =>
      (_state['players'] as List? ?? [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

  String? get _myRole =>
      (_state['me'] as Map?)?['role']?.toString();

  List<String> get _mafiaIds =>
      ((_state['mafiaMembers'] as List?) ?? [])
          .whereType<Map>()
          .map((item) => item['id'].toString())
          .toList();

  String _actionForRole() {
    switch (_myRole) {
      case 'mafia': return 'mafia_vote';
      case 'doctor': return 'doctor';
      case 'detective': return 'detective';
      default: return 'vote';
    }
  }

  String _instruction() {
    switch (_state['phase']) {
      case 'waiting':
        return 'انتظروا حتى ينضم 4 لاعبين على الأقل.';
      case 'night':
        switch (_myRole) {
          case 'mafia': return 'اختر لاعباً خارج المافيا للتصويت على قتله.';
          case 'doctor': return 'اختر لاعباً لحمايته، ويمكنك حماية نفسك.';
          case 'detective': return 'اختر لاعباً آخر للتحقق من هويته.';
          default: return 'انتظر انتهاء قرارات الليل.';
        }
      case 'discussion':
        return 'ناقشوا وجهاً لوجه. أي لاعب حي يستطيع إنهاء النقاش وبدء التصويت.';
      case 'voting':
        return 'صوّت للاعب الذي تريد إخراجه من اللعبة.';
      case 'finished':
        return _state['winner'] == 'mafia' ? 'فازت المافيا.' : 'فاز المواطنون.';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final phase = _state['phase']?.toString();
    final me = Map<String, dynamic>.from((_state['me'] as Map?) ?? {});
    final result = _state['investigationResult'] as Map?;
    final lastEvent = _state['lastEvent'] as Map?;
    final eligible = _players.where((player) {
      final id = player['id'].toString();
      if (phase == 'night' && _myRole == 'mafia') {
        return !_mafiaIds.contains(id);
      }
      if (phase == 'night' && _myRole == 'detective') {
        return id != (me['id']?.toString() ?? '');
      }
      return true;
    }).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('الغرفة ' + widget.roomCode),
          actions: [
            ValueListenableBuilder<bool>(
              valueListenable: MafiaAudio.instance.enabled,
              builder: (context, enabled, _) => IconButton(
                tooltip: enabled ? 'إيقاف الصوت' : 'تشغيل الصوت',
                onPressed: MafiaAudio.instance.toggle,
                icon: Icon(enabled ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: _gold),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _panelCard(
                child: Column(
                  children: [
                    Text(
                      _phaseName(phase),
                      style: const TextStyle(
                        color: _paleGold,
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'الجولة ' + (_state['round'] ?? 0).toString() +
                          ' • دورك: ' + _roleName(_myRole),
                      style: const TextStyle(color: _muted),
                    ),
                    const SizedBox(height: 12),
                    Text(_instruction(), textAlign: TextAlign.center),
                    if (_connecting) ...[
                      const SizedBox(height: 12),
                      const CircularProgressIndicator(color: _gold),
                    ],
                    if (_connectionError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _connectionError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _connecting = true;
                            _connectionError = null;
                          });
                          _connect();
                        },
                        child: const Text('إعادة الاتصال'),
                      ),
                    ],
                  ],
                ),
              ),
              if (lastEvent != null)
                _panelCard(
                  child: Text(
                    _eventText(lastEvent),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _paleGold),
                  ),
                ),
              if (result != null)
                _panelCard(
                  child: Text(
                    'نتيجة التحقيق: ' + result['nickname'].toString() +
                        ' — ' + (result['isMafia'] == true ? 'مافيا' : 'ليس مافيا'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _paleGold),
                  ),
                ),
              _panelCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'اللاعبون الأحياء',
                      style: TextStyle(
                        color: _paleGold,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._players.map((player) => ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.circle,
                        size: 10,
                        color: player['connected'] == true
                            ? Colors.greenAccent
                            : Colors.white30,
                      ),
                      title: Text(player['nickname']?.toString() ?? ''),
                      subtitle: Text(
                        player['connected'] == true ? 'متصل' : 'غير متصل',
                      ),
                    )),
                  ],
                ),
              ),
              if (phase == 'waiting')
                _actionButton(
                  'بدء اللعبة',
                  Icons.play_arrow_rounded,
                  _players.length >= 4 && !_busy ? () => _act('start') : null,
                ),
              if (phase == 'discussion')
                _actionButton(
                  'إنهاء النقاش وبدء التصويت',
                  Icons.how_to_vote_outlined,
                  _busy ? null : () => _act('end_discussion'),
                ),
              if (phase == 'night' &&
                  (_myRole == 'mafia' || _myRole == 'doctor' ||
                      _myRole == 'detective'))
                _panelCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _submitted ? 'تم إرسال قرارك، بانتظار الآخرين.' : 'اختر هدفك',
                        style: const TextStyle(
                          color: _paleGold,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...eligible.map((player) =>
                          _targetButton(player, _actionForRole())),
                    ],
                  ),
                ),
              if (phase == 'voting')
                _panelCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'التصويت العام',
                        style: TextStyle(
                          color: _paleGold,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...eligible.map((player) => _targetButton(player, 'vote')),
                    ],
                  ),
                ),
              if (phase == 'night' && _myRole == 'mafia')
                _panelCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'الدردشة السرية للمافيا',
                        style: TextStyle(
                          color: _paleGold,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._chat.map((message) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Text(
                          message['nickname'].toString() + ': ' +
                              message['text'].toString(),
                          style: const TextStyle(color: _muted),
                        ),
                      )),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _chatController,
                              maxLength: 300,
                              decoration: const InputDecoration(
                                hintText: 'رسالة سرية...',
                                counterText: '',
                              ),
                              onSubmitted: (_) => _sendChat(),
                            ),
                          ),
                          IconButton(
                            onPressed: _sendChat,
                            icon: const Icon(Icons.send, color: _gold),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              if (phase == 'finished')
                _panelCard(
                  child: Text(
                    _state['winner'] == 'mafia'
                        ? 'المافيا انتصرت!'
                        : 'المواطنون انتصروا!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _paleGold,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _targetButton(Map<String, dynamic> player, String action) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: OutlinedButton(
        onPressed: _busy || _submitted
            ? null
            : () => _act(action, targetId: player['id'].toString()),
        style: OutlinedButton.styleFrom(
          foregroundColor: _paleGold,
          side: const BorderSide(color: _gold),
          padding: const EdgeInsets.symmetric(vertical: 13),
        ),
        child: Text(player['nickname']?.toString() ?? 'لاعب'),
      ),
    );
  }

  Widget _actionButton(String label, IconData icon, VoidCallback? callback) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        height: 54,
        child: ElevatedButton.icon(
          onPressed: callback,
          icon: Icon(icon, color: _forest),
          label: Text(
            label,
            style: const TextStyle(
              color: _forest,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _gold,
            disabledBackgroundColor: _gold.withOpacity(.35),
          ),
        ),
      ),
    );
  }

  String _eventKey(dynamic raw) {
    if (raw is! Map) return '';
    return [raw['type']?.toString() ?? '', raw['nickname']?.toString() ?? '',
      raw['round']?.toString() ?? ''].join(':');
  }

  String _eventText(Map event) {
    switch (event['type']) {
      case 'game_started': return 'بدأت اللعبة. تم توزيع الأدوار سراً.';
      case 'night_kill': return 'لم ينجُ ' + event['nickname'].toString() + ' من الليل.';
      case 'no_kill': return 'مرّ الليل دون خروج لاعب.';
      case 'player_eliminated': return 'تم إخراج ' + event['nickname'].toString() + ' بالتصويت.';
      case 'vote_tie': return 'تعادل التصويت؛ لم يخرج أحد.';
      case 'voting_started': return 'بدأ التصويت العام.';
      case 'game_finished':
        return event['winner'] == 'mafia'
            ? 'انتهت اللعبة بفوز المافيا.'
            : 'انتهت اللعبة بفوز المواطنين.';
      default: return '';
    }
  }

  Widget _panelCard({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _gold.withOpacity(.22)),
      ),
      child: child,
    );
  }
}
