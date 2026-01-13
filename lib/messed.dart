import 'package:flutter/material.dart';
import 'package:vdocall/vdo_call.dart';
import 'api/api_server.dart';

class MessagesDialog extends StatelessWidget {
  final String userId;
  final RecorderLogic logic;

  const MessagesDialog({super.key, required this.userId, required this.logic});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("ประวัติการบันทึกของฉัน"),
      content: SizedBox(
        width: double.maxFinite,
        height: 300,
        child: FutureBuilder(
          future: ApiServer.get('/api/messages?user_id=$userId'),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final result = snapshot.data;
            if (result == null || result['success'] != true) {
              return Center(
                child: Text(
                  "เชื่อมต่อ Server ไม่ได้\n${result?['message'] ?? ''}",
                  textAlign: TextAlign.center,
                ),
              );
            }

            final List data = result['data'] ?? [];
            if (data.isEmpty) {
              return const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.video_library_outlined,
                      size: 48,
                      color: Colors.grey,
                    ),
                    SizedBox(height: 10),
                    Text(
                      "ยังไม่มีวิดีโอที่บันทึกไว้",
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              );
            }
            return ListView.separated(
              itemCount: data.length,
              separatorBuilder: (ctx, i) => const Divider(),
              itemBuilder: (ctx, i) {
                final item = data[i];
                return ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Colors.green,
                    child: Icon(Icons.check, color: Colors.white, size: 20),
                  ),
                  title: Text(
                    item['title'] ?? 'บันทึกสำเร็จ',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item['body'] ?? '-',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item['date'] ?? '',
                        style: TextStyle(fontSize: 11, color: Colors.grey[600]),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            logic.markMessagesAsRead();
            Navigator.pop(context);
          },
          child: const Text("ปิด"),
        ),
      ],
    );
  }
}
