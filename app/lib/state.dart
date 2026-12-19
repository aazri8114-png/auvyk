// AUVYK - created by azriinotdev | TikTok: realajriinii | Telegram: nobledevelopment
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

typedef J = Map<String, dynamic>;
J _j(dynamic x) => Map<String, dynamic>.from(x as Map);

class ApiError implements Exception {
  final String message;
  final int code;
  ApiError(this.message, [this.code = 0]);
  @override
  String toString() => message;
}

class AppState extends ChangeNotifier {
  String server = '';
  String? token;
  J? me;
  bool dark = false;
  bool ready = false;
  List<J> chats = [];
  final Map<int, List<J>> msgs = {};
  final Map<int, DateTime> _typing = {};
  Set<int> online = {};
  int? openId;
  void Function(String)? onToast;
  WebSocketChannel? _ws;
  Timer? _retry;
  DateTime _lastTyping = DateTime(2000);

  int get myId => me!['id'] as int;

  String _norm(String s) {
    s = s.trim();
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    if (s.isNotEmpty && !s.startsWith('http')) {
      final local = RegExp(r'^(\d|localhost)').hasMatch(s);
      s = '${local ? 'http' : 'https'}://$s';
    }
    return s;
  }

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    server = p.getString('server') ?? '';
    token = p.getString('token');
    dark = p.getBool('dark') ?? false;
    final m = p.getString('me');
    if (token != null && m != null) {
      me = _j(jsonDecode(m));
      ready = true;
      notifyListeners();
      _connect();
      try {
        me = _j((await _call('GET', '/api/me'))['user']);
        await _save();
        notifyListeners();
      } on ApiError catch (e) {
        if (e.code == 401) await logout();
      }
      return;
    }
    ready = true;
    notifyListeners();
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('server', server);
    await p.setBool('dark', dark);
    if (token != null) await p.setString('token', token!);
    if (me != null) await p.setString('me', jsonEncode(me));
  }

  Future<J> _call(String method, String path, [J? body]) async {
    final uri = Uri.parse('$server$path');
    final h = <String, String>{
      'Content-Type': 'application/json',
      if (token != null) 'Authorization': 'Bearer $token',
    };
    const to = Duration(seconds: 60);
    late http.Response r;
    try {
      if (method == 'GET') {
        r = await http.get(uri, headers: h).timeout(to);
      } else if (method == 'PUT') {
        r = await http.put(uri, headers: h, body: jsonEncode(body ?? {})).timeout(to);
      } else {
        r = await http.post(uri, headers: h, body: jsonEncode(body ?? {})).timeout(to);
      }
    } catch (_) {
      throw ApiError('Tidak bisa terhubung ke server');
    }
    J data = {};
    try {
      data = _j(jsonDecode(utf8.decode(r.bodyBytes)));
    } catch (_) {}
    if (r.statusCode >= 400) {
      throw ApiError((data['error'] ?? 'Error ${r.statusCode}').toString(), r.statusCode);
    }
    return data;
  }

  // ---------- auth ----------
  Future<void> auth(bool register, String srv, String email, String pass) async {
    server = _norm(srv);
    if (server.isEmpty) throw ApiError('Isi alamat server dulu');
    final d = await _call('POST', register ? '/api/register' : '/api/login',
        {'email': email.trim(), 'password': pass});
    token = d['token'] as String;
    me = _j(d['user']);
    await _save();
    _connect();
    notifyListeners();
  }

  Future<bool> usernameFree(String u) async {
    final d = await _call('GET', '/api/username/check?u=${Uri.encodeQueryComponent(u)}');
    return d['available'] == true;
  }

  Future<void> setup(String name, String username) async {
    final d = await _call('POST', '/api/setup', {'name': name, 'username': username});
    me = _j(d['user']);
    await _save();
    notifyListeners();
    loadChats();
  }

  Future<void> logout() async {
    _retry?.cancel();
    final w = _ws;
    _ws = null;
    w?.sink.close();
    final p = await SharedPreferences.getInstance();
    await p.remove('token');
    await p.remove('me');
    token = null;
    me = null;
    chats = [];
    msgs.clear();
    online = {};
    notifyListeners();
  }

  Future<void> setDark(bool v) async {
    dark = v;
    notifyListeners();
    await _save();
  }

  Future<void> updateProfile(String name, String bio) async {
    final d = await _call('PUT', '/api/me', {'name': name, 'bio': bio});
    me = _j(d['user']);
    await _save();
    notifyListeners();
  }

  // ---------- chats ----------
  Future<void> loadChats() async {
    try {
      final d = await _call('GET', '/api/chats');
      chats = (d['chats'] as List).map(_j).toList();
      if (openId != null) {
        for (final c in chats) {
          if (c['id'] == openId) c['unread'] = 0;
        }
      }
      notifyListeners();
    } on ApiError catch (_) {}
  }

  Future<void> loadMessages(int id) async {
    try {
      final d = await _call('GET', '/api/chats/$id/messages');
      msgs[id] = (d['messages'] as List).map(_j).toList();
      notifyListeners();
    } on ApiError catch (_) {}
  }

  Future<void> openChat(int id) async {
    openId = id;
    await loadMessages(id);
    markRead(id);
  }

  void closeChat(int id) {
    if (openId == id) openId = null;
  }

  void markRead(int chatId) {
    final l = msgs[chatId];
    if (l == null) return;
    final others = l.where((m) => m['senderId'] != myId).toList();
    if (others.isEmpty) return;
    _send({'type': 'read', 'chatId': chatId, 'upTo': others.last['id']});
    final i = chats.indexWhere((c) => c['id'] == chatId);
    if (i >= 0 && chats[i]['unread'] != 0) {
      chats[i]['unread'] = 0;
      notifyListeners();
    }
  }

  Future<List<J>> search(String q) async {
    final d = await _call('GET', '/api/users/search?q=${Uri.encodeQueryComponent(q)}');
    return (d['users'] as List).map(_j).toList();
  }

  Future<int> startDirect(int userId) async {
    final d = await _call('POST', '/api/chats/direct', {'userId': userId});
    await loadChats();
    return d['chatId'] as int;
  }

  Future<int> createGroup(String name, List<int> ids) async {
    final d = await _call('POST', '/api/chats/group', {'name': name, 'memberIds': ids});
    await loadChats();
    return d['chatId'] as int;
  }

  Future<void> leave(int chatId) async {
    await _call('POST', '/api/chats/$chatId/leave');
    msgs.remove(chatId);
    await loadChats();
  }

  Future<void> block(int userId, bool b) async {
    await _call('POST', '/api/block', {'userId': userId, 'block': b});
  }

  // ---------- realtime ----------
  void _send(J data) => _ws?.sink.add(jsonEncode(data));

  void send(int chatId, String text, int? replyTo) =>
      _send({'type': 'send', 'chatId': chatId, 'text': text, 'replyTo': replyTo});
  void edit(int id, String text) => _send({'type': 'edit', 'id': id, 'text': text});
  void deleteMsg(int id) => _send({'type': 'delete', 'id': id});
  void react(int id, String emoji) => _send({'type': 'react', 'id': id, 'emoji': emoji});

  void typing(int chatId) {
    final now = DateTime.now();
    if (now.difference(_lastTyping).inSeconds < 2) return;
    _lastTyping = now;
    _send({'type': 'typing', 'chatId': chatId});
  }

  bool isTyping(int chatId) {
    final t = _typing[chatId];
    return t != null && DateTime.now().difference(t).inSeconds < 4;
  }

  void _connect() {
    _retry?.cancel();
    if (token == null) return;
    final old = _ws;
    _ws = null;
    old?.sink.close();
    final u = server.replaceFirst('http', 'ws');
    final ch = WebSocketChannel.connect(Uri.parse('$u/ws?token=$token'));
    _ws = ch;
    ch.ready.catchError((_) {});
    ch.stream.listen(
      (raw) => _onEvent(raw as String),
      onDone: () {
        if (_ws == ch) _scheduleRetry();
      },
      onError: (_) {
        if (_ws == ch) _scheduleRetry();
      },
    );
  }

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 3), _connect);
  }

  void _onEvent(String raw) {
    final e = _j(jsonDecode(raw));
    switch (e['type']) {
      case 'online':
        online = (e['ids'] as List).map((x) => x as int).toSet();
        loadChats();
        for (final id in msgs.keys.toList()) {
          loadMessages(id);
        }
        break;
      case 'presence':
        {
        final id = e['userId'] as int;
        if (e['online'] == true) {
          online.add(id);
        } else {
          online.remove(id);
        }
        notifyListeners();
        break;
        }
      case 'message':
        {
        final m = _j(e['message']);
        final cid = m['chatId'] as int;
        final list = msgs.putIfAbsent(cid, () => []);
        if (!list.any((x) => x['id'] == m['id'])) list.add(m);
        if (openId == cid && m['senderId'] != myId) markRead(cid);
        loadChats();
        notifyListeners();
        break;
        }
      case 'message_updated':
        {
        final m = _j(e['message']);
        final list = msgs[m['chatId'] as int];
        if (list != null) {
          final i = list.indexWhere((x) => x['id'] == m['id']);
          if (i >= 0) list[i] = m;
        }
        loadChats();
        notifyListeners();
        break;
        }
      case 'typing':
        _typing[e['chatId'] as int] = DateTime.now();
        notifyListeners();
        Timer(const Duration(seconds: 4), notifyListeners);
        break;
      case 'read':
        {
        final i = chats.indexWhere((c) => c['id'] == e['chatId']);
        if (i >= 0) {
          chats[i]['readUpTo'] = e['readUpTo'];
          notifyListeners();
        }
        break;
        }
      case 'chats_changed':
        loadChats();
        break;
      case 'error':
        onToast?.call((e['text'] ?? 'Terjadi kesalahan').toString());
        break;
    }
  }
}
