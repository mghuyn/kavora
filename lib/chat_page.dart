import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';
import 'state.dart';
import 'ui.dart';

class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.state});

  final AppState state;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final List<Json> messages = [];
  Timer? refreshTimer, chatReconnect;
  StreamSubscription<int>? chatEvents;
  bool cloudChat = false;

  void _connectChat() {
    if (!mounted || !cloudChat || chatEvents != null) return;
    chatReconnect?.cancel();
    void ended() {
      chatEvents?.cancel();
      chatEvents = null;
      if (mounted && cloudChat) {
        chatReconnect?.cancel();
        chatReconnect = Timer(const Duration(seconds: 3), _connectChat);
      }
    }
    chatEvents = widget.state.api.events(path: '/api/chat/events').listen(
      (_) => unawaited(_loadLatest()),
      onError: (Object _) => ended(),
      onDone: ended,
      cancelOnError: true,
    );
  }

  void _setChatMode(bool enabled) {
    if (cloudChat == enabled) return;
    cloudChat = enabled;
    if (enabled) {
      _connectChat();
    } else {
      chatReconnect?.cancel();
      chatEvents?.cancel();
      chatEvents = null;
    }
  }
  String? error, nextCursor, revision;
  bool sending = false, loadingLatest = false, loadingOlder = false, hasMore = false;
  bool refreshQueued = false;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_stateChanged);
    refreshTimer = Timer.periodic(const Duration(seconds: 4), (_) => _loadLatest());
    _loadLatest(firstLoad: true);
  }

  void _stateChanged() {
    final next = widget.state.data?['revision']?.toString();
    if (next != revision) {
      revision = next;
      _loadLatest();
    }
  }

  String _url({String? before}) {
    final query = ['limit=40'];
    if (before != null) query.add('before=${Uri.encodeQueryComponent(before)}');
    return '/api/chat/messages?${query.join('&')}';
  }

  List<Json> _rows(dynamic value) => (value as List? ?? []).map((row) => Map<String, dynamic>.from(row as Map)).toList();

  void _merge(List<Json> incoming) {
    final byId = <String, Json>{for (final row in messages) row['id'].toString(): row};
    for (final row in incoming) byId[row['id'].toString()] = row;
    messages
      ..clear()
      ..addAll(byId.values)
      ..sort((a, b) {
        final time = a['createdAt'].toString().compareTo(b['createdAt'].toString());
        return time == 0 ? a['id'].toString().compareTo(b['id'].toString()) : time;
      });
  }

  bool get _atBottom => !scroll.hasClients || scroll.position.maxScrollExtent - scroll.offset < 96;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.jumpTo(scroll.position.maxScrollExtent);
    });
  }

  Future<void> _loadLatest({bool firstLoad = false}) async {
    if (loadingLatest) {
      refreshQueued = true;
      return;
    }
    loadingLatest = true;
    final followBottom = firstLoad || _atBottom;
    try {
      final response = Map<String, dynamic>.from(await widget.state.api.request(_url()) as Map);
      if (!mounted) return;
      final incoming = _rows(response['messages']);
      _setChatMode(response['chatMode'] == 'firebase');
      setState(() {
        if (firstLoad) {
          messages
            ..clear()
            ..addAll(incoming);
          hasMore = response['hasMore'] == true;
          nextCursor = response['nextCursor']?.toString();
        } else {
          _merge(incoming);
        }
        error = null;
      });
      if (followBottom) _scrollToBottom();
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      loadingLatest = false;
      if (refreshQueued && mounted) {
        refreshQueued = false;
        unawaited(_loadLatest());
      }
    }
  }

  Future<void> _loadOlder() async {
    if (loadingOlder || !hasMore || nextCursor == null) return;
    loadingOlder = true;
    final oldOffset = scroll.hasClients ? scroll.offset : 0.0;
    final oldExtent = scroll.hasClients ? scroll.position.maxScrollExtent : 0.0;
    try {
      final response = Map<String, dynamic>.from(await widget.state.api.request(_url(before: nextCursor)) as Map);
      if (!mounted) return;
      final incoming = _rows(response['messages']);
      setState(() {
        _merge(incoming);
        hasMore = response['hasMore'] == true;
        nextCursor = response['nextCursor']?.toString();
        error = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!scroll.hasClients) return;
        final addedExtent = scroll.position.maxScrollExtent - oldExtent;
        scroll.jumpTo(oldOffset + addedExtent);
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      loadingOlder = false;
    }
  }

  Future<void> _send() async {
    final body = input.text.trim();
    if (body.isEmpty || sending) return;
    setState(() => sending = true);
    try {
      final result = Map<String, dynamic>.from(await widget.state.api.request('/api/chat/messages', body: {'body': body}) as Map);
      if (!mounted) return;
      input.clear();
      setState(() {
        _merge([result]);
        error = null;
      });
      _scrollToBottom();
      unawaited(_loadLatest());
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  DateTime? _date(Json row) => DateTime.tryParse(row['createdAt']?.toString() ?? '')?.toLocal();

  String _dayLabel(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    if (day == today) return 'Hôm nay';
    if (day == today.subtract(const Duration(days: 1))) return 'Hôm qua';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  String _sentAt(Json row) {
    final date = _date(row);
    if (date == null) return '';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _message(Json row, int index) {
    final mine = row['userId'] == widget.state.user['id'];
    final date = _date(row);
    final previous = index == 0 ? null : _date(messages[index - 1]);
    final showDay = date != null && (previous == null || previous.year != date.year || previous.month != date.month || previous.day != date.day);
    final name = row['senderName']?.toString() ?? 'Nhân viên';
    final avatar = name.trim().isEmpty ? 'N' : name.trim().substring(0, 1).toUpperCase();

    return Column(
      children: [
        if (showDay)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(_dayLabel(date), style: const TextStyle(color: muted, fontSize: 12)),
          ),
        Align(
          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!mine)
                CircleAvatar(
                  radius: 15,
                  backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .14),
                  child: Text(
                    avatar,
                    style: const TextStyle(color: ink, fontWeight: FontWeight.w800),
                  ),
                ),
              if (!mine) const SizedBox(width: 8),
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 460),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                  decoration: BoxDecoration(
                    color: mine ? Theme.of(context).colorScheme.primary : Colors.white,
                    border: mine ? null : Border.all(color: line),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(mine ? 18 : 5),
                      bottomRight: Radius.circular(mine ? 5 : 18),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!mine) Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      if (!mine) const SizedBox(height: 3),
                      Text(row['body']?.toString() ?? '', style: TextStyle(color: mine ? Colors.white : ink, height: 1.3)),
                      const SizedBox(height: 3),
                      Text(_sentAt(row), style: TextStyle(color: mine ? Colors.white70 : muted, fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    cloudChat = false;
    chatReconnect?.cancel();
    chatEvents?.cancel();
    refreshTimer?.cancel();
    widget.state.removeListener(_stateChanged);
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Panel(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.forum_outlined)),
          title: const Text('Nhóm nội bộ', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(widget.state.live ? 'Đang đồng bộ' : 'Đang kết nối', style: const TextStyle(color: muted, fontSize: 12)),
          trailing: IconButton(onPressed: _loadLatest, icon: const Icon(Icons.refresh_rounded)),
        ),
        const Divider(height: 1),
        if (error != null)
          Container(
            width: double.infinity,
            color: const Color(0xFFFFF1EF),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(error!, style: const TextStyle(color: Color(0xFFAA3023), fontSize: 12)),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadLatest,
            child: messages.isEmpty && loadingLatest
                ? const Center(child: CircularProgressIndicator())
                : NotificationListener<ScrollNotification>(
                    onNotification: (event) {
                      if (event.metrics.pixels < 80) unawaited(_loadOlder());
                      return false;
                    },
                    child: ListView.builder(
                      controller: scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      itemCount: messages.isEmpty ? 1 : messages.length + 1,
                      itemBuilder: (context, index) {
                        if (messages.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.only(top: 92),
                            child: Center(child: Text('Chưa có tin nhắn trong nhóm.')),
                          );
                        }
                        if (index == 0) {
                          return hasMore
                              ? Center(
                                  child: TextButton(onPressed: loadingOlder ? null : _loadOlder, child: Text(loadingOlder ? 'Đang tải…' : 'Xem tin cũ hơn')),
                                )
                              : const SizedBox(height: 4);
                        }
                        return _message(messages[index - 1], index - 1);
                      },
                    ),
                  ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1000,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: 'Nhắn vào nhóm…', counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Gửi tin nhắn',
                onPressed: sending ? null : _send,
                icon: sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
