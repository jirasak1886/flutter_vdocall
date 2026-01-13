import 'dart:io';
import 'package:flutter/material.dart';
import 'package:vdocall/vdo_call.dart';
import 'package:vdocall/messed.dart';

class RecorderUIScreen extends StatefulWidget {
  const RecorderUIScreen({super.key});

  @override
  State<RecorderUIScreen> createState() => _RecorderUIScreenState();
}

class _RecorderUIScreenState extends State<RecorderUIScreen> {
  final RecorderLogic _logic = RecorderLogic();

  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _logic.init();
    _logic.startAutoCheckMessages();
    _logic.onStopResult.listen((result) {
      if (!mounted) return;
      _processStoppedVideo(result);
    });
  }

  @override
  void dispose() {
    _logic.stopMessageCheck();

    _logic.removeListener(_onLogicChanged);
    _logic.disposeLogic();
    super.dispose();
  }

  void _onLogicChanged() {}

  Future<void> _processStoppedVideo(Map<String, dynamic> result) async {
    if (_isProcessing) return;

    _isProcessing = true;

    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    if (result['success'] == false) {
      _showResultDialog(isSuccess: false, message: result['message']);
      _isProcessing = false;
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Text("กำลังอัปโหลดขึ้น Server..."),
          ],
        ),
      ),
    );

    try {
      final File videoFile = result['file'];
      final uploadRes = await _logic.uploadFile(videoFile);

      if (mounted) Navigator.pop(context);

      if (mounted) {
        _showResultDialog(
          isSuccess: uploadRes['success'] == true,
          message: uploadRes['success'] == true
              ? "อัปโหลดและบันทึกเรียบร้อย"
              : "บันทึกในเครื่องแล้ว แต่ Server Error: ${uploadRes['message']}",
        );
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      _showResultDialog(isSuccess: false, message: "เกิดข้อผิดพลาด: $e");
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _handleStart() async {
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
    final errorMsg = await _logic.startRecording();

    if (errorMsg != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text("❌ $errorMsg")));
    }
  }

  Future<void> _handleStop() async {
    if (_isProcessing) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Expanded(child: Text("กำลังบันทึกไฟล์...")),
          ],
        ),
      ),
    );

    await _logic.stopRecording();
  }

  void _showResultDialog({required bool isSuccess, required String message}) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isSuccess ? "สำเร็จ" : "แจ้งเตือน"),
        content: Text(isSuccess ? "✅ $message" : "⚠️ $message"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("ตกลง"),
          ),
        ],
      ),
    );
  }

  void _openMessagesDialog() {
    showDialog(
      context: context,
      builder: (context) {
        return MessagesDialog(userId: _logic.myUserId, logic: _logic);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _logic,
      builder: (context, child) {
        final color = _logic.isPaused
            ? Colors.amber[700]!
            : (_logic.isRecording ? Colors.redAccent : Colors.blueAccent);

        return Scaffold(
          backgroundColor: _logic.isRecording
              ? const Color(0xFF2C0B0B)
              : const Color(0xFFF5F8FF),
          appBar: AppBar(
            title: const Text(
              "Evidence Recorder",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: color,
            foregroundColor: Colors.white,
            centerTitle: true,
            actions: [
              IconButton(
                tooltip: "Messages",
                onPressed: () {
                  _logic.markMessagesAsRead();
                  _openMessagesDialog();
                },
                icon: Badge(
                  label: Text('${_logic.unreadMessageCount}'),
                  isLabelVisible: _logic.unreadMessageCount > 0,
                  backgroundColor: Colors.red,
                  child: const Icon(Icons.mail_outline),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                _buildSettingsCard(),
                const Spacer(),
                _buildStatusCircle(color),
                const Spacer(),
                _buildActionButton(color),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSettingsCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        child: Column(
          children: [
            SwitchListTile(
              title: const Text("แสดงแถบเวลาลอย"),
              subtitle: const Text("แสดงปุ่มหยุด/เวลาบนหน้าจออื่น"),
              secondary: const Icon(Icons.layers_outlined),
              value: _logic.showFloatingButton,
              activeThumbColor: Colors.redAccent,
              onChanged: (val) {
                if (_logic.isRecording) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("ไม่สามารถปิดได้ขณะกำลังบันทึก"),
                    ),
                  );
                } else {
                  _logic.toggleFloatingButton(val);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCircle(Color color) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.3),
            blurRadius: 30,
            spreadRadius: 5,
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(
            _logic.isRecording
                ? Icons.fiber_manual_record
                : Icons.videocam_outlined,
            size: 60,
            color: color,
          ),
          const SizedBox(height: 10),
          Text(
            _logic.timerText,
            style: TextStyle(
              fontSize: 48,
              fontWeight: FontWeight.bold,
              color: Colors.grey[800],
            ),
          ),
          Text(
            _logic.isRecording ? "กำลังบันทึก..." : "พร้อมใช้งาน",
            style: TextStyle(color: color, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(Color color) {
    return Padding(
      padding: const EdgeInsets.all(30),
      child: SizedBox(
        width: double.infinity,
        height: 60,
        child: ElevatedButton.icon(
          onPressed: _logic.isRecording ? _handleStop : _handleStart,
          style: ElevatedButton.styleFrom(
            backgroundColor: color,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(30),
            ),
            elevation: 5,
          ),
          icon: Icon(
            _logic.isRecording ? Icons.stop_circle : Icons.circle,
            size: 28,
          ),
          label: Text(
            _logic.isRecording ? "หยุดและบันทึก" : "เริ่มอัดหน้าจอ",
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }
}
