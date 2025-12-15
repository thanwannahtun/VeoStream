import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:intl/intl.dart'; // Add this to pubspec.yaml for time formatting
import 'package:veostreaming/constants.dart';

const String groupId = "group-1";

// Simple Model
class Message {
  final String sender;
  final String content;
  final DateTime timestamp;
  final bool isMe; // Helper to check if I sent it

  Message({
    required this.sender,
    required this.content,
    required this.timestamp,
    required this.isMe,
  });

  factory Message.fromJson(Map<String, dynamic> json, String myId) {
    return Message(
      sender: json['sender'] ?? 'Anonymous',
      content: json['content'] ?? '',
      timestamp: json['timestamp'] != null
          ? DateTime.parse(json['timestamp'].toString())
          : DateTime.now(),
      isMe: json['sender'] == myId,
    );
  }
}

class GroupChatScreen extends StatefulWidget {
  final String userId;

  const GroupChatScreen({super.key, required this.userId});

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  late IO.Socket socket;
  List<Message> chatMessages = [];
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool isConnected = false;
  String? typingUser;

  @override
  void initState() {
    super.initState();
    initSocket();
  }

  @override
  void dispose() {
    socket.disconnect();
    socket.dispose();
    _msgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // --- Socket Logic ---
  void initSocket() {
    socket = IO.io(
      SERVER_URL,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect() // We connect manually
          .build(),
    );

    socket.connect();

    socket.onConnect((_) {
      debugPrint("✅ Connected to Socket Server");
      setState(() => isConnected = true);

      // Join the specific group
      socket.emit("join-group", {"groupId": groupId, "userId": widget.userId});
    });

    // 1. Listen for Incoming Messages
    socket.on("new-group-message", (data) {
      if (context.mounted) {
        setState(() {
          chatMessages.add(Message.fromJson(data, widget.userId));
        });
        _scrollToBottom();
      }
    });

    // 2. Listen for History (Sync)
    socket.on("group-history", (data) {
      if (context.mounted) {
        final List<dynamic> list = data;
        setState(() {
          chatMessages = list
              .map((e) => Message.fromJson(e, widget.userId))
              .toList();
        });
        _scrollToBottom();
      }
    });

    // 3. Listen for Typing status
    socket.on("user-typing", (data) {
      if (context.mounted) setState(() => typingUser = data['user']);
    });

    socket.on("user-stop-typing", (_) {
      if (context.mounted) setState(() => typingUser = null);
    });

    socket.onDisconnect((_) {
      if (context.mounted) setState(() => isConnected = false);
    });
  }

  void _sendMessage() {
    if (_msgController.text.trim().isEmpty) return;

    final content = _msgController.text.trim();

    // Emit to server
    socket.emit("send-group-message", {
      "groupId": groupId,
      "sender": widget.userId,
      // Using ID as sender for logic
      "content": content,
      "timestamp": DateTime.now().toIso8601String(),
    });

    // Stop typing indicator
    socket.emit("stop-typing", {"groupId": groupId, "sender": widget.userId});

    _msgController.clear();
  }

  void _scrollToBottom() {
    // Scroll to bottom after a slight delay to allow rendering
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // --- UI Build ---
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Group Chat"),
            Text(
              isConnected ? "Online" : "Connecting...",
              style: TextStyle(
                fontSize: 12,
                color: isConnected ? Colors.greenAccent : Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => socket.emit("join-group", {
              "groupId": groupId,
              "userId": widget.userId,
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          // Chat List Area
          Expanded(
            child: chatMessages.isEmpty
                ? const Center(
                    child: Text(
                      "No messages yet. Say Hi! 👋",
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: chatMessages.length,
                    itemBuilder: (context, index) {
                      final msg = chatMessages[index];
                      final isMe = msg.isMe;
                      return _buildMessageBubble(msg, isMe);
                    },
                  ),
          ),

          // Typing Indicator
          if (typingUser != null)
            Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 5),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "$typingUser is typing...",
                  style: const TextStyle(
                    color: Colors.blueAccent,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ),

          // Input Area
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 5,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    decoration: InputDecoration(
                      hintText: "Type a message...",
                      filled: true,
                      fillColor: Colors.grey[100],
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                    ),
                    onChanged: (val) {
                      // Simple typing throttle could be added here
                      if (val.isNotEmpty) {
                        socket.emit("typing", {
                          "groupId": groupId,
                          "sender": widget.userId,
                        });
                      } else {
                        socket.emit("stop-typing", {
                          "groupId": groupId,
                          "sender": widget.userId,
                        });
                      }
                    },
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  backgroundColor: Theme.of(context).primaryColor,
                  child: IconButton(
                    icon: const Icon(Icons.send, color: Colors.white, size: 20),
                    onPressed: _sendMessage,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Message msg, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isMe ? Colors.blue[600] : Colors.grey[300],
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
            bottomRight: isMe ? Radius.zero : const Radius.circular(16),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe) ...[
              Text(
                msg.sender,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: Colors.grey[800],
                ),
              ),
              const SizedBox(height: 4),
            ],
            Text(
              msg.content,
              style: TextStyle(
                color: isMe ? Colors.white : Colors.black87,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.bottomRight,
              child: Text(
                DateFormat('hh:mm a').format(msg.timestamp),
                style: TextStyle(
                  fontSize: 10,
                  color: isMe ? Colors.white70 : Colors.black54,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
