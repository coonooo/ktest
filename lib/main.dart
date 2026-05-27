import 'dart:async';

import 'package:flutter/material.dart';
import 'src/rust/api/zenoh_api.dart';
import 'src/rust/frb_generated.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  runApp(const ZenohExampleApp());
}

class ZenohExampleApp extends StatelessWidget {
  const ZenohExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Zenoh (Rust FFI)',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
      ),
      home: const ZenohHomePage(),
    );
  }
}

class ZenohHomePage extends StatefulWidget {
  const ZenohHomePage({super.key});

  @override
  State<ZenohHomePage> createState() => _ZenohHomePageState();
}

class _ZenohHomePageState extends State<ZenohHomePage> {
  static const _keyExpr = 'uav/discovery/UAV_A';

  ConnState _connState = ConnState.disconnected;
  String? _error;

  final _messageController = TextEditingController();
  final _messages = <_ChatMessage>[];

  StreamSubscription<String>? _subscription;

  Future<void> _connect() async {
    setState(() {
      _connState = ConnState.connecting;
      _error = null;
    });

    try {
      final result = zenohConnect();
      if (result != 'Connected') {
        setState(() {
          _connState = ConnState.disconnected;
          _error = result;
        });
        return;
      }

      final stream = zenohSubscribe(keyExpr: _keyExpr);
      final sub = stream.listen(
        (payload) {
          setState(() {
            _messages.insert(0, _ChatMessage(
              content: payload,
              keyExpr: _keyExpr,
              timestamp: DateTime.now(),
            ));
          });
        },
        onError: (Object error) {
          setState(() => _error = 'Stream error: $error');
        },
      );

      setState(() {
        _subscription = sub;
        _connState = ConnState.connected;
      });
    } catch (error) {
      setState(() {
        _connState = ConnState.disconnected;
        _error = 'Connection failed: $error';
      });
    }
  }

  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    try {
      final result = zenohPublish(keyExpr: _keyExpr, payload: text);
      _messageController.clear();
      if (result.startsWith('Publish failed') ||
          result.startsWith('Error')) {
        setState(() => _error = result);
      }
    } catch (error) {
      setState(() => _error = 'Publish error: $error');
    }
  }

  void _disconnect() {
    _subscription?.cancel();
    zenohDisconnect();
    setState(() {
      _subscription = null;
      _connState = ConnState.disconnected;
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zenoh Pub/Sub (Rust)'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        actions: [
          _buildStatusChip(),
          if (_connState == ConnState.connected)
            IconButton(
              icon: const Icon(Icons.link_off),
              tooltip: 'Disconnect',
              onPressed: _disconnect,
            ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            MaterialBanner(
              content: Text(_error!),
              backgroundColor: Theme.of(context).colorScheme.errorContainer,
              actions: [
                TextButton(
                  onPressed: () => setState(() => _error = null),
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          Expanded(child: _buildMessageList()),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildStatusChip() {
    final (label, color, icon) = switch (_connState) {
      ConnState.connecting => ('Connecting...', Colors.orange, Icons.sync),
      ConnState.connected => ('Connected', Colors.green, Icons.check_circle),
      ConnState.disconnected => ('Disconnected', Colors.red, Icons.error),
    };

    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label, style: TextStyle(color: color, fontSize: 12)),
      backgroundColor: color.withAlpha(30),
      side: BorderSide.none,
    );
  }

  Widget _buildMessageList() {
    if (_messages.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.chat_bubble_outline, size: 64,
                color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 16),
            Text('No messages yet',
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.outline)),
            const SizedBox(height: 8),
            Text('Connect and send a message to begin',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline)),
          ],
        ),
      );
    }

    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(8),
      itemCount: _messages.length,
      itemBuilder: (context, index) => _buildMessageCard(_messages[index]),
    );
  }

  Widget _buildMessageCard(_ChatMessage msg) {
    final time = '${msg.timestamp.hour.toString().padLeft(2, '0')}:'
        '${msg.timestamp.minute.toString().padLeft(2, '0')}:'
        '${msg.timestamp.second.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(msg.keyExpr,
                    style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.primary,
                        fontFamily: 'monospace')),
                const Spacer(),
                Text(time,
                    style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.outline)),
              ],
            ),
            const SizedBox(height: 6),
            Text(msg.content),
          ],
        ),
      ),
    );
  }

  Widget _buildInputBar() {
    final connected = _connState == ConnState.connected;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _messageController,
                enabled: connected,
                decoration: InputDecoration(
                  hintText: connected ? 'Type a message...' : 'Not connected',
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                onSubmitted: (_) => _sendMessage(),
              ),
            ),
            const SizedBox(width: 8),
            if (connected)
              FloatingActionButton.small(
                onPressed: _sendMessage,
                child: const Icon(Icons.send),
              )
            else
              FloatingActionButton.small(
                onPressed: _connect,
                child: const Icon(Icons.play_arrow),
              ),
          ],
        ),
      ),
    );
  }
}

enum ConnState { connecting, connected, disconnected }

class _ChatMessage {
  final String content;
  final String keyExpr;
  final DateTime timestamp;

  _ChatMessage({
    required this.content,
    required this.keyExpr,
    required this.timestamp,
  });
}
