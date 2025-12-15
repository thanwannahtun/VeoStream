import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../constants.dart';

class VideoRoomScreen extends StatefulWidget {
  final String videoId;
  final String videoName;

  const VideoRoomScreen({
    super.key,
    required this.videoId,
    required this.videoName,
  });

  @override
  State<VideoRoomScreen> createState() => _VideoRoomScreenState();
}

class _VideoRoomScreenState extends State<VideoRoomScreen> {
  late IO.Socket socket;
  VideoPlayerController? _controller;
  final String userId = const Uuid().v4().substring(0, 8); // Random ID

  // State variables
  int viewerCount = 0;
  List<Map<String, dynamic>> chatMessages = [];
  final TextEditingController _msgController = TextEditingController();

  // For Reaction Animations
  List<Widget> reactions = [];

  @override
  void initState() {
    super.initState();
    initSocket();
    initVideoPlayer();
  }

  void initVideoPlayer() {
    // Determine the full stream URL
    final url = '$STREAM_URL_PREFIX${widget.videoId}';

    _controller = VideoPlayerController.networkUrl(Uri.parse(url))
      ..initialize().then((_) {
        setState(() {});
        _controller!.play();
      });

    // Optional: Send progress updates to server every second
    _controller!.addListener(() {
      if (_controller!.value.isPlaying) {
        // You can implement 'progress-update' emission here if needed
      }
    });
  }

  void initSocket() {
    socket = IO.io(
      SERVER_URL,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .build(),
    );

    socket.connect();

    socket.onConnect((_) {
      print('Connected to socket server');

      // 1. Join the Room
      socket.emit('join-video', {'videoId': widget.videoId, 'userId': userId});
    });

    // 2. Listen for Viewer Updates
    socket.on('viewer-update', (data) {
      if (mounted) setState(() => viewerCount = data['viewerCount']);
    });

    socket.on('viewer-count', (data) {
      if (mounted) setState(() => viewerCount = data['count']);
    });

    // 3. Listen for Playback Sync (Watch Party)
    socket.on('playback-sync', (data) {
      final action = data['action'];
      final time = data['currentTime'];

      // Avoid loops: check if we are already close to that time/state
      if (action == 'play') {
        _controller?.seekTo(Duration(seconds: (time as num).toInt()));
        _controller?.play();
      } else if (action == 'pause') {
        _controller?.pause();
      } else if (action == 'seek') {
        _controller?.seekTo(Duration(seconds: (time as num).toInt()));
      }
    });

    // 4. Listen for Chat
    socket.on('new-comment', (data) {
      if (mounted) {
        setState(() {
          chatMessages.add(data);
        });
      }
    });

    // 5. Listen for Reactions
    socket.on('video-reaction', (data) {
      triggerReactionAnim(data['reaction']);
    });
  }

  // --- Actions ---

  void sendSyncCommand(String action) {
    // Send to server so others sync to me
    socket.emit('sync-playback', {
      'videoId': widget.videoId,
      'action': action,
      'currentTime': _controller!.value.position.inSeconds,
    });

    // Perform locally
    if (action == 'play') _controller?.play();
    if (action == 'pause') _controller?.pause();
  }

  void sendComment() {
    if (_msgController.text.trim().isEmpty) return;

    socket.emit('send-comment', {
      'videoId': widget.videoId,
      'userId': userId,
      'message': _msgController.text,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });

    _msgController.clear();
  }

  void sendReaction(String emoji) {
    socket.emit('send-reaction', {
      'videoId': widget.videoId,
      'reaction': emoji,
      'currentTime': _controller!.value.position.inSeconds,
    });
    // Optimistically show it locally too
    // triggerReactionAnim(emoji); // The server broadcasts back, so we might duplicate if we do this
  }

  void triggerReactionAnim(String emoji) {
    // Add a floating widget to the stack
    final id = DateTime.now().toString();
    setState(() {
      reactions.add(
        Positioned(
          key: Key(id),
          bottom: 100,
          right:
              20 +
              (DateTime.now().millisecond % 100)
                  .toDouble(), // Randomize pos slightly
          child: FloatingReaction(
            emoji: emoji,
            onComplete: () {
              // Remove from list to save memory
              if (mounted) {
                setState(() {
                  reactions.removeWhere((w) => w.key == Key(id));
                });
              }
            },
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    socket.emit('leave-video', {'videoId': widget.videoId});
    socket.disconnect();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      // backgroundColor: Colors.transparent.withAlpha(50),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                // --- Video Player Area ---
                AspectRatio(
                  aspectRatio: _controller!.value.aspectRatio,
                  // full screen for every device
                  // aspectRatio:
                  //     MediaQuery.of(context).size.width /
                  //     (MediaQuery.heightOf(context)) - AppBar().preferredSize.height,
                  child: _controller != null && _controller!.value.isInitialized
                      ? Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            Expanded(child: VideoPlayer(_controller!)),
                            _buildControls(),
                            // --- Reaction Buttons Overlay (Bottom Right) ---
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Column(
                                children: [
                                  _reactionBtn("❤️"),
                                  _reactionBtn("😂"),
                                  _reactionBtn("🔥"),
                                  _reactionBtn("👍"),
                                ],
                              ),
                            ),
                          ],
                        )
                      : const Center(child: CircularProgressIndicator()),
                ),

                // --- Stats Bar ---
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Row(
                    children: [
                      const Icon(Icons.remove_red_eye, color: Colors.red),
                      const SizedBox(width: 8),
                      Text(
                        "$viewerCount Live Viewers",
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const Spacer(),
                      Text(
                        "User ID: $userId",
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                // --- Input Area ---
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _msgController,
                          decoration: const InputDecoration(
                            hintText: "Say something...",
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send),
                        onPressed: sendComment,
                      ),
                    ],
                  ),
                ),

                // --- Chat Area ---
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: chatMessages.length,
                  itemBuilder: (context, index) {
                    final msg = chatMessages[index];
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.grey[200],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            msg['userId'] ?? 'Anon',
                            style: TextStyle(
                              color: Colors.blue[800],
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            msg['message'] ?? '',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),

          // --- Floating Reactions Overlay ---
          ...reactions,
        ],
      ),
    );
  }

  Widget _reactionBtn(String emoji) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: FloatingActionButton.small(
        heroTag: emoji,
        backgroundColor: Colors.white10,
        onPressed: () => sendReaction(emoji),
        elevation: 0,
        child: Text(emoji, style: const TextStyle(fontSize: 20)),
      ),
    );
  }

  Widget _buildControls() {
    return Container(
      color: Colors.black45,
      height: 50,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            icon: const Icon(Icons.play_arrow, color: Colors.white),
            onPressed: () => sendSyncCommand('play'),
          ),
          IconButton(
            icon: const Icon(Icons.pause, color: Colors.white),
            onPressed: () => sendSyncCommand('pause'),
          ),
          IconButton(
            icon: const Icon(Icons.sync, color: Colors.green),
            onPressed: () {
              // Request sync to current time
              sendSyncCommand('seek');
            },
          ),
        ],
      ),
    );
  }
}

// Helper Widget for Floating Animation
class FloatingReaction extends StatefulWidget {
  final String emoji;
  final VoidCallback onComplete;

  const FloatingReaction({
    super.key,
    required this.emoji,
    required this.onComplete,
  });

  @override
  State<FloatingReaction> createState() => _FloatingReactionState();
}

class _FloatingReactionState extends State<FloatingReaction>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _offset;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );
    _opacity = Tween<double>(begin: 1.0, end: 0.0).animate(_controller);
    _offset = Tween<double>(
      begin: 0,
      end: -200,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward().then((_) => widget.onComplete());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _offset.value),
          child: Opacity(opacity: _opacity.value, child: child),
        );
      },
      child: Text(widget.emoji, style: const TextStyle(fontSize: 40)),
    );
  }
}
