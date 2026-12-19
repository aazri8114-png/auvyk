// AUVYK - created by azriinotdev | TikTok: realajriinii | Telegram: nobledevelopment
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'state.dart';

final app = AppState();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

const accent = Color(0xFF4F46E5);
const credit = 'Created by azriinotdev\nTikTok: realajriinii\nTelegram: nobledevelopment';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  app.onToast = (t) => messengerKey.currentState?.showSnackBar(SnackBar(content: Text(t)));
  runApp(const Root());
  app.init();
}

Color soft(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? const Color(0xFF242424) : const Color(0xFFEFEFEF);
Color muted(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? Colors.white54 : Colors.black54;

ThemeData buildTheme(bool dark) {
  final bg = dark ? const Color(0xFF0E0E0E) : Colors.white;
  final fg = dark ? Colors.white : const Color(0xFF111111);
  final scheme = ColorScheme(
    brightness: dark ? Brightness.dark : Brightness.light,
    primary: fg,
    onPrimary: bg,
    secondary: accent,
    onSecondary: Colors.white,
    error: const Color(0xFFD32F2F),
    onError: Colors.white,
    surface: bg,
    onSurface: fg,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(backgroundColor: bg, foregroundColor: fg, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bg,
      indicatorColor: dark ? const Color(0xFF2A2A2A) : const Color(0xFFEAEAEA),
    ),
    dividerColor: dark ? Colors.white12 : Colors.black12,
  );
}

String hm(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

bool sameDay(int a, int b) {
  final x = DateTime.fromMillisecondsSinceEpoch(a), y = DateTime.fromMillisecondsSinceEpoch(b);
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

String dayLabel(int ms) {
  final now = DateTime.now().millisecondsSinceEpoch;
  if (sameDay(ms, now)) return 'Hari ini';
  if (sameDay(ms, now - 86400000)) return 'Kemarin';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class Root extends StatelessWidget {
  const Root({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (_, __) => MaterialApp(
        title: 'AUVYK',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: messengerKey,
        theme: buildTheme(app.dark),
        home: !app.ready
            ? const Scaffold(body: Center(child: Text('AUVYK', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 4))))
            : app.me == null
                ? const AuthPage()
                : app.me!['username'] == null
                    ? const SetupPage()
                    : const HomePage(),
      ),
    );
  }
}

class Avatar extends StatelessWidget {
  final String name;
  final bool online;
  final double r;
  const Avatar(this.name, {super.key, this.online = false, this.r = 24});
  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Stack(children: [
      CircleAvatar(
        radius: r,
        backgroundColor: soft(context),
        child: Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: r * .8)),
      ),
      if (online)
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 13,
            height: 13,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle, border: Border.all(color: bg, width: 2)),
          ),
        ),
    ]);
  }
}

// ======================= AUTH =======================
// Tingkat: 0 Sangat lemah, 1 Lemah, 2 Sedang, 3 Kuat, 4 Sangat kuat (sama dengan server)
int pwLevel(String p, String email) {
  final low = p.toLowerCase();
  final local = email.split('@').first.toLowerCase();
  const common = ['password', '12345678', '123456789', 'qwerty', '11111111', 'iloveyou', 'admin123', 'auvyk', 'abcdefgh'];
  if (p.length < 8 || common.any(low.contains) || (local.length >= 3 && low.contains(local))) return 0;
  var s = 1;
  if (p.length >= 12) s++;
  if (RegExp(r'[a-z]').hasMatch(p) && RegExp(r'[A-Z]').hasMatch(p)) s++;
  if (RegExp(r'\d').hasMatch(p)) s++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
  return s <= 2 ? 1 : s - 1;
}

const pwLabels = ['Sangat lemah', 'Lemah', 'Sedang', 'Kuat', 'Sangat kuat'];

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final srv = TextEditingController(text: app.server);
  final email = TextEditingController();
  final pass = TextEditingController();
  bool reg = false, busy = false, hide = true;
  String? err;

  Future<void> go() async {
    if (reg && pwLevel(pass.text, email.text.trim().toLowerCase()) < 2) {
      setState(() => err = 'Password terlalu lemah. Minimal tingkat Sedang');
      return;
    }
    setState(() {
      busy = true;
      err = null;
    });
    try {
      await app.auth(reg, srv.text, email.text, pass.text);
    } on ApiError catch (e) {
      if (mounted) setState(() => err = e.message);
    } catch (e) {
      if (mounted) setState(() => err = 'Gagal: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget meter() {
    final lv = pwLevel(pass.text, email.text.trim().toLowerCase());
    final shown = pass.text.isEmpty ? -1 : lv;
    final tips = <String>[];
    if (pass.text.length < 12) tips.add('12+ karakter');
    if (!(RegExp(r'[a-z]').hasMatch(pass.text) && RegExp(r'[A-Z]').hasMatch(pass.text))) tips.add('huruf besar & kecil');
    if (!RegExp(r'\d').hasMatch(pass.text)) tips.add('angka');
    if (!RegExp(r'[^A-Za-z0-9]').hasMatch(pass.text)) tips.add('simbol');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: Container(
                height: 5,
                margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                decoration: BoxDecoration(
                  color: i <= shown - 1 ? (shown <= 1 ? Theme.of(context).colorScheme.error : accent) : soft(context),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Text(
          pass.text.isEmpty
              ? 'Gunakan minimal 8 karakter'
              : 'Keamanan: ${pwLabels[lv]}${lv < 2 ? ' (belum diterima)' : lv == 4 ? ' ✓' : ''}'
                  '${lv < 4 && tips.isNotEmpty ? '\nTambah: ${tips.join(', ')}' : ''}',
          style: TextStyle(fontSize: 12, color: muted(context)),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('AUVYK', textAlign: TextAlign.center, style: TextStyle(fontSize: 36, fontWeight: FontWeight.w800, letterSpacing: 6)),
              const SizedBox(height: 4),
              Text('Chat simpel & cepat', textAlign: TextAlign.center, style: TextStyle(color: muted(context))),
              const SizedBox(height: 28),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: srv,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Alamat server (contoh: auvyk.onrender.com)', border: OutlineInputBorder()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Gmail / Email', border: OutlineInputBorder()),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: reg ? 8 : 12),
                child: TextField(
                  controller: pass,
                  obscureText: hide,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'Password',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(icon: Icon(hide ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => hide = !hide)),
                  ),
                ),
              ),
              if (reg) meter(),
              if (err != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(err!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
              FilledButton(
                onPressed: busy ? null : go,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(reg ? 'Daftar' : 'Masuk'),
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  reg = !reg;
                  err = null;
                }),
                child: Text(reg ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar'),
              ),
              const SizedBox(height: 24),
              Text(credit, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted(context))),
            ]),
          ),
        ),
      ),
    );
  }
}

// ======================= SETUP (nama + username unik) =======================
class SetupPage extends StatefulWidget {
  const SetupPage({super.key});
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final name = TextEditingController();
  final user = TextEditingController();
  bool? free;
  String hint = '';
  bool busy = false;
  int _seq = 0;

  Future<void> _check(String v) async {
    final u = v.trim().toLowerCase();
    final my = ++_seq;
    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(u)) {
      setState(() {
        free = false;
        hint = u.isEmpty ? '' : '3-20 karakter: huruf kecil, angka, _';
      });
      return;
    }
    setState(() {
      free = null;
      hint = 'Memeriksa...';
    });
    try {
      final ok = await app.usernameFree(u);
      if (!mounted || my != _seq) return;
      setState(() {
        free = ok;
        hint = ok ? '@$u tersedia' : 'Username sudah dipakai';
      });
    } catch (_) {
      if (mounted && my == _seq) setState(() => hint = 'Tidak bisa memeriksa, cek koneksi');
    }
  }

  Future<void> _save() async {
    setState(() => busy = true);
    try {
      await app.setup(name.text.trim(), user.text.trim().toLowerCase());
    } on ApiError catch (e) {
      app.onToast?.call(e.message);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ok = free == true && name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(actions: [TextButton(onPressed: app.logout, child: const Text('Keluar'))]),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Siapa nama kamu?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('Nama ini tampil ke teman. Username (@) dibuat sekali, hanya ada satu di AUVYK, dan tidak bisa diganti atau dipakai orang lain.', style: TextStyle(color: muted(context))),
            const SizedBox(height: 24),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nama', hintText: 'contoh: azri', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: user,
              autocorrect: false,
              onChanged: _check,
              decoration: const InputDecoration(labelText: 'Username', hintText: 'azridevauvyk', prefixText: '@', border: OutlineInputBorder()),
            ),
            if (hint.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(hint, style: TextStyle(fontSize: 12, color: free == false ? Theme.of(context).colorScheme.error : (free == true ? accent : muted(context)))),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: ok && !busy ? _save : null,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: busy ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Lanjut')),
            ),
          ]),
        ),
      ),
    );
  }
}

// ======================= HOME =======================
class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;

  void _new() {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.person_add_alt),
            title: const Text('Chat baru'),
            onTap: () {
              Navigator.pop(c);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const NewChatPage(group: false)));
            },
          ),
          ListTile(
            leading: const Icon(Icons.group_add_outlined),
            title: const Text('Grup baru'),
            onTap: () {
              Navigator.pop(c);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const NewChatPage(group: true)));
            },
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tab == 0 ? 'AUVYK' : 'Pengaturan', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1))),
      body: tab == 0 ? const ChatList() : const SettingsView(),
      floatingActionButton: tab == 0 ? FloatingActionButton(onPressed: _new, child: const Icon(Icons.edit_outlined)) : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.chat_bubble_outline), selectedIcon: Icon(Icons.chat_bubble), label: 'Chat'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Pengaturan'),
        ],
      ),
    );
  }
}

class ChatList extends StatelessWidget {
  const ChatList({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        if (app.chats.isEmpty) {
          return Center(child: Text('Belum ada chat.\nTekan tombol pensil untuk mulai.', textAlign: TextAlign.center, style: TextStyle(color: muted(context))));
        }
        return RefreshIndicator(
          onRefresh: app.loadChats,
          child: ListView.builder(
            itemCount: app.chats.length,
            itemBuilder: (_, i) {
              final c = app.chats[i];
              final last = c['last'] as Map?;
              final unread = (c['unread'] ?? 0) as int;
              final isOnline = c['peerId'] != null && app.online.contains(c['peerId']);
              final typing = app.isTyping(c['id'] as int);
              return ListTile(
                leading: Avatar(c['title'] ?? '', online: isOnline),
                title: Text(c['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                subtitle: Text(
                  typing ? 'sedang mengetik...' : (last == null ? 'Belum ada pesan' : last['text'].toString()),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: typing ? accent : null),
                ),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  if (last != null) Text(hm(last['createdAt'] as int), style: TextStyle(fontSize: 12, color: muted(context))),
                  if (unread > 0)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                      child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                ]),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatPage(c['id'] as int))),
              );
            },
          ),
        );
      },
    );
  }
}

// ======================= NEW CHAT =======================
class NewChatPage extends StatefulWidget {
  final bool group;
  const NewChatPage({super.key, required this.group});
  @override
  State<NewChatPage> createState() => _NewChatPageState();
}

class _NewChatPageState extends State<NewChatPage> {
  final q = TextEditingController();
  final gname = TextEditingController();
  List<J> results = [];
  final Map<int, String> selected = {};
  bool busy = false;

  void toast(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _search(String s) async {
    if (s.trim().isEmpty) {
      setState(() => results = []);
      return;
    }
    try {
      final r = await app.search(s.trim());
      if (mounted) setState(() => results = r);
    } catch (_) {}
  }

  Future<void> _open(int id) async {
    try {
      final cid = await app.startDirect(id);
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ChatPage(cid)));
    } on ApiError catch (e) {
      toast(e.message);
    }
  }

  Future<void> _create() async {
    if (gname.text.trim().isEmpty) return toast('Isi nama grup');
    if (selected.isEmpty) return toast('Pilih minimal 1 anggota');
    setState(() => busy = true);
    try {
      final cid = await app.createGroup(gname.text.trim(), selected.keys.toList());
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ChatPage(cid)));
    } on ApiError catch (e) {
      toast(e.message);
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.group ? 'Grup baru' : 'Chat baru')),
      floatingActionButton: widget.group ? FloatingActionButton(onPressed: busy ? null : _create, child: const Icon(Icons.check)) : null,
      body: Column(children: [
        if (widget.group)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(controller: gname, decoration: const InputDecoration(labelText: 'Nama grup', border: OutlineInputBorder())),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: q,
            onChanged: _search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari nama, @username, atau email lengkap', border: OutlineInputBorder()),
          ),
        ),
        Expanded(
          child: ListView(children: [
            for (final u in results)
              widget.group
                  ? CheckboxListTile(
                      value: selected.containsKey(u['id']),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          selected[u['id'] as int] = u['name'];
                        } else {
                          selected.remove(u['id']);
                        }
                      }),
                      secondary: Avatar(u['name'] ?? ''),
                      title: Text(u['name'] ?? ''),
                      subtitle: u['username'] != null ? Text('@${u['username']}') : null,
                    )
                  : ListTile(
                      leading: Avatar(u['name'] ?? ''),
                      title: Text(u['name'] ?? ''),
                      subtitle: u['username'] != null ? Text('@${u['username']}') : null,
                      onTap: () => _open(u['id'] as int),
                    ),
          ]),
        ),
      ]),
    );
  }
}

// ======================= CHAT =======================
class ChatPage extends StatefulWidget {
  final int chatId;
  const ChatPage(this.chatId, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final ctrl = TextEditingController();
  J? reply;
  J? editing;

  @override
  void initState() {
    super.initState();
    app.openChat(widget.chatId);
  }

  @override
  void dispose() {
    app.closeChat(widget.chatId);
    ctrl.dispose();
    super.dispose();
  }

  J get chat => app.chats.firstWhere((c) => c['id'] == widget.chatId,
      orElse: () => <String, dynamic>{'id': widget.chatId, 'title': 'Chat', 'type': 'direct'});

  void _submit() {
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    if (editing != null) {
      app.edit(editing!['id'] as int, text);
    } else {
      app.send(widget.chatId, text, reply?['id'] as int?);
    }
    ctrl.clear();
    setState(() {
      reply = null;
      editing = null;
    });
  }

  Future<void> _menu(String v) async {
    try {
      if (v == 'block') {
        await app.block(chat['peerId'] as int, true);
        app.onToast?.call('Pengguna diblokir');
      } else if (v == 'unblock') {
        await app.block(chat['peerId'] as int, false);
        app.onToast?.call('Blokir dibuka');
      } else if (v == 'leave') {
        await app.leave(widget.chatId);
        if (mounted) Navigator.pop(context);
      }
    } on ApiError catch (e) {
      app.onToast?.call(e.message);
    }
  }

  void _actions(J m, bool mine) {
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final e in ['👍', '❤️', '😂', '😮', '😢', '🙏'])
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    app.react(m['id'] as int, e);
                    Navigator.pop(c);
                  },
                  child: Padding(padding: const EdgeInsets.all(8), child: Text(e, style: const TextStyle(fontSize: 26))),
                ),
            ]),
          ),
          ListTile(
            leading: const Icon(Icons.reply),
            title: const Text('Balas'),
            onTap: () {
              Navigator.pop(c);
              setState(() {
                reply = m;
                editing = null;
              });
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy),
            title: const Text('Salin'),
            onTap: () {
              Clipboard.setData(ClipboardData(text: m['text'].toString()));
              Navigator.pop(c);
            },
          ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () {
                Navigator.pop(c);
                setState(() {
                  editing = m;
                  reply = null;
                  ctrl.text = m['text'].toString();
                });
              },
            ),
          if (mine)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Hapus untuk semua'),
              onTap: () {
                app.deleteMsg(m['id'] as int);
                Navigator.pop(c);
              },
            ),
        ]),
      ),
    );
  }

  Widget _bubble(J m, List<J> list, bool mine, bool group, int readUpTo) {
    final cs = Theme.of(context).colorScheme;
    final deleted = m['deleted'] == true;
    final fg = mine ? cs.onPrimary : cs.onSurface;
    final sub = fg.withAlpha(150);
    final reactions = Map<String, dynamic>.from(m['reactions'] as Map? ?? {});
    J? quoted;
    if (m['replyTo'] != null) {
      final i = list.indexWhere((x) => x['id'] == m['replyTo']);
      if (i >= 0) quoted = list[i];
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .78),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
        decoration: BoxDecoration(color: mine ? cs.primary : soft(context), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (group && !mine) Text(m['senderName'] ?? '', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
          if (m['replyTo'] != null)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.only(left: 8),
              decoration: BoxDecoration(border: Border(left: BorderSide(color: sub, width: 2))),
              child: Text(
                quoted == null ? 'Pesan' : (quoted['deleted'] == true ? 'Pesan dihapus' : quoted['text'].toString()),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: sub),
              ),
            ),
          Text(deleted ? 'Pesan ini dihapus' : m['text'].toString(),
              style: TextStyle(color: deleted ? sub : fg, fontStyle: deleted ? FontStyle.italic : FontStyle.normal)),
          if (reactions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 4, children: [
                for (final e in reactions.entries) Text('${e.key}${(e.value as List).length}', style: const TextStyle(fontSize: 13)),
              ]),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (m['edited'] == true && !deleted) Text('diedit  ', style: TextStyle(fontSize: 10, color: sub)),
              Text(hm(m['createdAt'] as int), style: TextStyle(fontSize: 10, color: sub)),
              if (mine && !deleted) Text((m['id'] as int) <= readUpTo ? '  ✓✓' : '  ✓', style: TextStyle(fontSize: 10, color: sub)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final ch = chat;
        final list = app.msgs[widget.chatId] ?? <J>[];
        final group = ch['type'] == 'group';
        final peer = ch['peerId'] as int?;
        final readUpTo = (ch['readUpTo'] ?? 0) as int;
        String sub = '';
        if (app.isTyping(widget.chatId)) {
          sub = 'sedang mengetik...';
        } else if (group) {
          sub = '${ch['memberCount'] ?? ''} anggota';
        } else if (peer != null && app.online.contains(peer)) {
          sub = 'online';
        }
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Row(children: [
              Avatar(ch['title'] ?? '', online: peer != null && app.online.contains(peer), r: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(ch['title'] ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12, color: accent)),
                ]),
              ),
            ]),
            actions: [
              PopupMenuButton<String>(
                onSelected: _menu,
                itemBuilder: (_) => group
                    ? [const PopupMenuItem(value: 'leave', child: Text('Keluar grup'))]
                    : [
                        const PopupMenuItem(value: 'block', child: Text('Blokir')),
                        const PopupMenuItem(value: 'unblock', child: Text('Buka blokir')),
                      ],
              ),
            ],
          ),
          body: Column(children: [
            Expanded(
              child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                itemCount: list.length,
                itemBuilder: (_, i) {
                  final idx = list.length - 1 - i;
                  final m = list[idx];
                  final mine = m['senderId'] == app.myId;
                  final newDay = idx == 0 || !sameDay(list[idx - 1]['createdAt'] as int, m['createdAt'] as int);
                  return Column(children: [
                    if (newDay)
                      Container(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                        decoration: BoxDecoration(color: soft(context), borderRadius: BorderRadius.circular(12)),
                        child: Text(dayLabel(m['createdAt'] as int), style: TextStyle(fontSize: 12, color: muted(context))),
                      ),
                    Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: GestureDetector(
                        onLongPress: m['deleted'] == true ? null : () => _actions(m, mine),
                        child: _bubble(m, list, mine, group, readUpTo),
                      ),
                    ),
                  ]);
                },
              ),
            ),
            if (reply != null || editing != null)
              Container(
                color: soft(context),
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                child: Row(children: [
                  Icon(editing != null ? Icons.edit_outlined : Icons.reply, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(editing != null ? 'Edit pesan' : 'Membalas: ${reply!['text']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => setState(() {
                      if (editing != null) ctrl.clear();
                      reply = null;
                      editing = null;
                    }),
                  ),
                ]),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => app.typing(widget.chatId),
                      decoration: InputDecoration(
                        hintText: 'Tulis pesan',
                        filled: true,
                        fillColor: soft(context),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(onPressed: _submit, icon: Icon(editing != null ? Icons.check : Icons.send)),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}

// ======================= SETTINGS =======================
class SettingsView extends StatelessWidget {
  const SettingsView({super.key});

  void _edit(BuildContext context) {
    final name = TextEditingController(text: app.me!['name']);
    final bio = TextEditingController(text: app.me!['bio'] ?? '');
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Edit profil'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(controller: bio, decoration: const InputDecoration(labelText: 'Bio')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              try {
                await app.updateProfile(name.text, bio.text);
                if (c.mounted) Navigator.pop(c);
              } on ApiError catch (e) {
                app.onToast?.call(e.message);
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final me = app.me!;
        return ListView(children: [
          ListTile(
            leading: Avatar(me['name'] ?? '', r: 28),
            title: Text(me['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
            subtitle: Text([
              if (me['username'] != null) '@${me['username']}',
              '${me['email']}',
              if ((me['bio'] ?? '').toString().isNotEmpty) me['bio'],
            ].join('\n')),
            isThreeLine: true,
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(context)),
          ),
          const Divider(),
          SwitchListTile(title: const Text('Mode gelap'), value: app.dark, onChanged: app.setDark),
          ListTile(leading: const Icon(Icons.dns_outlined), title: const Text('Server'), subtitle: Text(app.server)),
          ListTile(leading: const Icon(Icons.logout), title: const Text('Keluar'), onTap: app.logout),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              const Text('AUVYK v1.0.0', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
              const SizedBox(height: 8),
              SelectableText(credit, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: muted(context))),
            ]),
          ),
        ]);
      },
    );
  }
}
