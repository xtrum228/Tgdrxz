import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

const supaUrl = String.fromEnvironment('SUPABASE_URL');
const supaKey = String.fromEnvironment('SUPABASE_KEY');

SupabaseClient get sb => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supaUrl, anonKey: supaKey);
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => CupertinoApp(
        title: 'TGChat',
        debugShowCheckedModeBanner: false,
        theme: const CupertinoThemeData(primaryColor: CupertinoColors.activeBlue),
        home: StreamBuilder<AuthState>(
          stream: sb.auth.onAuthStateChange,
          builder: (_, __) =>
              sb.auth.currentSession == null ? const AuthPage() : const ChatsPage(),
        ),
      );
}

void alert(BuildContext c, String msg) => showCupertinoDialog(
      context: c,
      builder: (_) => CupertinoAlertDialog(
        content: Text(msg),
        actions: [
          CupertinoDialogAction(
              child: const Text('OK'), onPressed: () => Navigator.pop(c))
        ],
      ),
    );

// ---------- Вход / регистрация ----------
class AuthPage extends StatefulWidget {
  const AuthPage({super.key});
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final email = TextEditingController();
  final pass = TextEditingController();
  bool busy = false;

  Future<void> go(bool signUp) async {
    setState(() => busy = true);
    try {
      final e = email.text.trim(), p = pass.text;
      if (signUp) {
        final r = await sb.auth.signUp(email: e, password: p);
        if (r.session == null && mounted) {
          alert(context, 'Аккаунт создан. Если включено подтверждение почты, подтверди её и войди.');
        }
      } else {
        await sb.auth.signInWithPassword(email: e, password: p);
      }
    } on AuthException catch (e) {
      if (mounted) alert(context, e.message);
    } catch (e) {
      if (mounted) alert(context, 'Ошибка: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(CupertinoIcons.paperplane_fill,
                    size: 72, color: CupertinoColors.activeBlue),
                const SizedBox(height: 12),
                const Text('TGChat',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold)),
                const SizedBox(height: 32),
                CupertinoTextField(
                  controller: email,
                  placeholder: 'Почта',
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  padding: const EdgeInsets.all(14),
                ),
                const SizedBox(height: 12),
                CupertinoTextField(
                  controller: pass,
                  placeholder: 'Пароль (мин. 6 символов)',
                  obscureText: true,
                  padding: const EdgeInsets.all(14),
                ),
                const SizedBox(height: 20),
                if (busy)
                  const CupertinoActivityIndicator()
                else ...[
                  SizedBox(
                    width: double.infinity,
                    child: CupertinoButton.filled(
                        onPressed: () => go(false), child: const Text('Войти')),
                  ),
                  CupertinoButton(
                      onPressed: () => go(true),
                      child: const Text('Создать аккаунт')),
                ],
              ],
            ),
          ),
        ),
      );
}

// ---------- Список чатов ----------
class ChatsPage extends StatefulWidget {
  const ChatsPage({super.key});
  @override
  State<ChatsPage> createState() => _ChatsPageState();
}

class _ChatsPageState extends State<ChatsPage> {
  final me = sb.auth.currentUser!.id;
  Map<String, String> emails = {};
  bool loading = false;
  late final Stream<List<Map<String, dynamic>>> stream = sb
      .from('messages')
      .stream(primaryKey: ['id']).order('created_at', ascending: false);

  @override
  void initState() {
    super.initState();
    loadProfiles();
  }

  Future<void> loadProfiles() async {
    if (loading) return;
    loading = true;
    try {
      final rows = await sb.from('profiles').select();
      if (mounted) {
        setState(() => emails = {
              for (final r in rows) r['id'] as String: r['email'] as String
            });
      }
    } catch (_) {}
    loading = false;
  }

  Future<void> newChat() async {
    final c = TextEditingController();
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (_) => CupertinoAlertDialog(
        title: const Text('Новый чат'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
              controller: c,
              placeholder: 'Почта собеседника',
              keyboardType: TextInputType.emailAddress,
              autocorrect: false),
        ),
        actions: [
          CupertinoDialogAction(
              child: const Text('Отмена'),
              onPressed: () => Navigator.pop(context, false)),
          CupertinoDialogAction(
              child: const Text('Открыть'),
              onPressed: () => Navigator.pop(context, true)),
        ],
      ),
    );
    if (ok != true) return;
    final rows = await sb
        .from('profiles')
        .select()
        .eq('email', c.text.trim().toLowerCase());
    if (!mounted) return;
    if (rows.isEmpty) {
      alert(context, 'Пользователь не найден. Пусть сначала зарегистрируется.');
      return;
    }
    final id = rows.first['id'] as String;
    setState(() => emails[id] = rows.first['email'] as String);
    open(id);
  }

  void open(String id) => Navigator.push(
      context,
      CupertinoPageRoute(
          builder: (_) => ChatPage(peerId: id, peerEmail: emails[id] ?? 'Чат')));

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: const Text('Чаты'),
          leading: CupertinoButton(
            padding: EdgeInsets.zero,
            child: const Text('Выйти'),
            onPressed: () => sb.auth.signOut(),
          ),
          trailing: CupertinoButton(
            padding: EdgeInsets.zero,
            onPressed: newChat,
            child: const Icon(CupertinoIcons.square_pencil),
          ),
        ),
        child: SafeArea(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: stream,
            builder: (_, snap) {
              final msgs = snap.data ?? [];
              final last = <String, Map<String, dynamic>>{};
              for (final m in msgs) {
                final peer = m['sender_id'] == me
                    ? m['receiver_id'] as String
                    : m['sender_id'] as String;
                last.putIfAbsent(peer, () => m);
              }
              if (last.keys.any((k) => !emails.containsKey(k))) loadProfiles();
              if (last.isEmpty) {
                return const Center(
                    child: Text('Пока пусто. Нажми ✎ и найди человека по почте.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: CupertinoColors.systemGrey)));
              }
              final ids = last.keys.toList();
              return ListView.separated(
                itemCount: ids.length,
                separatorBuilder: (_, __) => const Padding(
                  padding: EdgeInsets.only(left: 72),
                  child: SizedBox(
                    height: 0.5,
                    width: double.infinity,
                    child: ColoredBox(color: CupertinoColors.separator),
                  ),
                ),
                itemBuilder: (_, i) {
                  final id = ids[i];
                  final m = last[id]!;
                  final name = emails[id] ?? 'Пользователь';
                  final preview = m['file_url'] != null
                      ? '📎 ${m['file_name'] ?? 'Файл'}'
                      : (m['text'] ?? '') as String;
                  return GestureDetector(
                    onTap: () => open(id),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(children: [
                        Container(
                          width: 52,
                          height: 52,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: CupertinoColors.activeBlue,
                            shape: BoxShape.circle,
                          ),
                          child: Text(name[0].toUpperCase(),
                              style: const TextStyle(
                                  color: CupertinoColors.white, fontSize: 20)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600, fontSize: 17)),
                                const SizedBox(height: 2),
                                Text(preview,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: CupertinoColors.systemGrey)),
                              ]),
                        ),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      );
}

// ---------- Чат ----------
class ChatPage extends StatefulWidget {
  final String peerId, peerEmail;
  const ChatPage({super.key, required this.peerId, required this.peerEmail});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final me = sb.auth.currentUser!.id;
  final input = TextEditingController();
  bool uploading = false;
  late final Stream<List<Map<String, dynamic>>> stream = sb
      .from('messages')
      .stream(primaryKey: ['id']).order('created_at', ascending: false);

  Future<void> sendText() async {
    final t = input.text.trim();
    if (t.isEmpty) return;
    input.clear();
    try {
      await sb.from('messages')
          .insert({'sender_id': me, 'receiver_id': widget.peerId, 'text': t});
    } catch (e) {
      if (mounted) alert(context, 'Не отправилось: $e');
    }
  }

  Future<void> sendFile() async {
    final res = await FilePicker.platform.pickFiles();
    final path = res?.files.single.path;
    if (path == null) return;
    final name = res!.files.single.name;
    final ext = name.contains('.') ? name.split('.').last : 'bin';
    final key = '$me/${DateTime.now().millisecondsSinceEpoch}.$ext';
    setState(() => uploading = true);
    try {
      await sb.storage.from('files').upload(key, File(path));
      final url = sb.storage.from('files').getPublicUrl(key);
      await sb.from('messages').insert({
        'sender_id': me,
        'receiver_id': widget.peerId,
        'file_url': url,
        'file_name': name,
      });
    } catch (e) {
      if (mounted) alert(context, 'Файл не отправился: $e');
    }
    if (mounted) setState(() => uploading = false);
  }

  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(middle: Text(widget.peerEmail)),
        child: SafeArea(
          child: Column(children: [
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: stream,
                builder: (_, snap) {
                  final msgs = (snap.data ?? []).where((m) {
                    final s = m['sender_id'], r = m['receiver_id'];
                    return (s == me && r == widget.peerId) ||
                        (s == widget.peerId && r == me);
                  }).toList();
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(10),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) => Bubble(m: msgs[i], mine: msgs[i]['sender_id'] == me),
                  );
                },
              ),
            ),
            if (uploading) const Padding(
              padding: EdgeInsets.all(4), child: CupertinoActivityIndicator()),
            Container(
              padding: const EdgeInsets.fromLTRB(4, 6, 8, 6),
              color: CupertinoColors.systemGrey6,
              child: Row(children: [
                CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onPressed: sendFile,
                    child: const Icon(CupertinoIcons.paperclip, size: 26)),
                Expanded(
                  child: CupertinoTextField(
                    controller: input,
                    placeholder: 'Сообщение',
                    minLines: 1,
                    maxLines: 5,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: CupertinoColors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: CupertinoColors.systemGrey4),
                    ),
                  ),
                ),
                CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    onPressed: sendText,
                    child: const Icon(CupertinoIcons.arrow_up_circle_fill, size: 32)),
              ]),
            ),
          ]),
        ),
      );
}

class Bubble extends StatelessWidget {
  final Map<String, dynamic> m;
  final bool mine;
  const Bubble({super.key, required this.m, required this.mine});

  @override
  Widget build(BuildContext context) {
    final fg = mine ? CupertinoColors.white : CupertinoColors.black;
    final isFile = m['file_url'] != null;
    final child = isFile
        ? GestureDetector(
            onTap: () => launchUrl(Uri.parse(m['file_url']),
                mode: LaunchMode.externalApplication),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(CupertinoIcons.doc_fill, color: fg),
              const SizedBox(width: 8),
              Flexible(
                child: Text(m['file_name'] ?? 'Файл',
                    style: TextStyle(color: fg, decoration: TextDecoration.underline)),
              ),
            ]),
          )
        : Text(m['text'] ?? '', style: TextStyle(color: fg, fontSize: 17));
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        constraints:
            BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: mine ? CupertinoColors.activeBlue : CupertinoColors.systemGrey5,
          borderRadius: BorderRadius.circular(18),
        ),
        child: child,
      ),
    );
  }
}
