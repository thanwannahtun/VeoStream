import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:veostreaming/screens/group_chat_screen.dart';

import '../constants.dart';
import '../models/video_model.dart';
import 'video_room_screen.dart';
import 'package:uuid/uuid.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<VideoModel> videos = [];
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    fetchVideos();
  }

  Future<void> fetchVideos() async {
    try {
      final response = await http.get(Uri.parse('$SERVER_URL/api/videos'));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final List<dynamic> videoList = data['videos'];
        setState(() {
          videos = videoList.map((e) => VideoModel.fromJson(e)).toList();
          isLoading = false;
        });
      }
    } catch (e) {
      print("Error fetching videos: $e");
      setState(() => isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("VeoStream")),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: videos.length,
              itemBuilder: (context, index) {
                final video = videos[index];
                return ListTile(
                  leading: const Icon(Icons.video_library),
                  title: Text(video.name),
                  subtitle: Text("${video.viewers} watching now"),
                  trailing: const Icon(Icons.arrow_forward),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => VideoRoomScreen(
                          videoId: video.id,
                          videoName: video.name,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          // Example navigation
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) {
                return GroupChatScreen(userId: "Wanna");
              },
            ),
          );
        },
        child: const Icon(Icons.chat),
      ),
    );
  }
}
