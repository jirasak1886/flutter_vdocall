import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:awesome_notifications/awesome_notifications.dart';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:flutter_screen_recording/flutter_screen_recording.dart';
import 'package:gal/gal.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'api/api_server.dart';

final _globalActionStream = StreamController<String>.broadcast();

@pragma("vm:entry-point")
Future<void> onActionReceivedMethod(ReceivedAction action) async {
  if (action.buttonKeyPressed == 'STOP_ACTION') _globalActionStream.add("STOP");
}

class RecorderLogic extends ChangeNotifier {
  final String myUserId = "mobile_user_01";

  bool isRecording = false;
  bool isPaused = false;
  bool showFloatingButton = true;
  int _seconds = 0;
  int unreadMessageCount = 0;
  Timer? _messageCheckTimer;

  Timer? _timer;
  Timer? _fileWatcherTimer;
  final _stopResultController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onStopResult => _stopResultController.stream;
  String get timerText =>
      "${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}";
  File get _cmdFile => File('${Directory.systemTemp.path}/overlay_command.txt');

  Future<void> init() async {
    await _requestPermissions();
    _initNotifications();
    _setupQuickActions();
    _globalActionStream.stream.listen((event) {
      if (event == "STOP") stopRecording();
    });
  }

  void disposeLogic() {
    _timer?.cancel();
    _fileWatcherTimer?.cancel();
    _globalActionStream.close();
    _stopResultController.close();
    _messageCheckTimer?.cancel();
  }

  void startAutoCheckMessages() {
    _messageCheckTimer?.cancel();

    _messageCheckTimer = Timer.periodic(const Duration(seconds: 5), (
      timer,
    ) async {
      try {
        final result = await ApiServer.checkStatus(userId: myUserId);
        if (result['success'] == true) {
          final data = result['data'];
          int serverCount = 0;
          if (data is Map) {
            var rawCount = data['unread_count'];
            if (rawCount is int) {
              serverCount = rawCount;
            } else if (rawCount is String) {
              serverCount = int.tryParse(rawCount) ?? 0;
            }
          }
          if (serverCount > unreadMessageCount) {
            debugPrint("New message detected! Count: $serverCount");

            await AwesomeNotifications().createNotification(
              content: NotificationContent(
                id: 8888,
                channelKey: 'recorder_channel',
                title: '🔔 มีข้อความใหม่!',
                body: 'คุณมี $serverCount รายการที่ยังไม่ได้อ่าน',
                notificationLayout: NotificationLayout.Default,
                wakeUpScreen: true,
                category: NotificationCategory.Message,
              ),
            );

            unreadMessageCount = serverCount;
            notifyListeners();
          } else if (serverCount != unreadMessageCount) {
            debugPrint(
              "Syncing count... Server: $serverCount / Local: $unreadMessageCount",
            );

            unreadMessageCount = serverCount;
            notifyListeners();
          }
        }
      } catch (e) {
        debugPrint("⚠️ AutoCheck Error: $e");
      }
    });
  }

  void stopMessageCheck() {
    _messageCheckTimer?.cancel();
  }

  Future<void> markMessagesAsRead() async {
    unreadMessageCount = 0;
    notifyListeners();
    try {
      await ApiServer.markAsRead(myUserId);
      debugPrint("ส่งคำสั่งลบจุดแดงไป Server สำเร็จ");
    } catch (e) {
      debugPrint("แจ้ง Server ไม่สำเร็จ: $e");
    }
  }

  Future<String?> startRecording() async {
    if (isRecording) return null;

    showFloatingButton = true;
    _updateState();

    if (!await FlutterOverlayWindow.isPermissionGranted()) {
      await FlutterOverlayWindow.requestPermission();
      if (!await FlutterOverlayWindow.isPermissionGranted()) {
        return "Overlay Permission Denied";
      }
    }

    try {
      await WakelockPlus.enable();
      final fileName = "evidence_${DateTime.now().millisecondsSinceEpoch}";
      final started = await FlutterScreenRecording.startRecordScreenAndAudio(
        fileName,
        titleNotification: "Evidence Recorder",
        messageNotification: "Recording...",
      );

      if (!started) return "ไม่สามารถเริ่มการบันทึกได้";
      _seconds = 0;
      _updateState(recording: true, paused: false);
      _startTimer();
      _startFileWatcher();
      _ensureOverlayShown();

      return null;
    } catch (e) {
      log("💥 Error Start: $e");
      return "เกิดข้อผิดพลาด: $e";
    }
  }

  Future<Map<String, dynamic>?> stopRecording() async {
    if (!isRecording) return null;
    try {
      _timer?.cancel();
      await WakelockPlus.disable();
      await AwesomeNotifications().cancel(888);
      final rawPath = await FlutterScreenRecording.stopRecordScreen;
      _updateState(recording: false, paused: false);
      if (!showFloatingButton) {
        FlutterOverlayWindow.closeOverlay().catchError((_) => null);
        _fileWatcherTimer?.cancel();
      }

      if (rawPath.isEmpty) return _notifyStopError("ไฟล์เสียหาย (Path Empty)");
      final rawFile = File(rawPath);
      await _waitFileStable(rawFile);
      final tempDir = await Directory.systemTemp.createTemp("evidence_");
      final finalPath =
          "${tempDir.path}/ev_${DateTime.now().millisecondsSinceEpoch}.mp4";
      final finalFile = await rawFile.copy(finalPath);
      if (!await Gal.hasAccess()) await Gal.requestAccess();
      Gal.putVideo(finalFile.path).catchError((e) => log("Gal Error: $e"));

      final result = {"success": true, "file": finalFile};
      _stopResultController.add(result);
      return result;
    } catch (e) {
      log("Error Stop: $e");
      return _notifyStopError(e.toString());
    }
  }

  Future<Map<String, dynamic>> uploadFile(File file) async {
    return await ApiServer.upload(
      '/api/uploadvdo',
      file,
      fields: {'user_id': myUserId},
    );
  }

  Future<void> toggleFloatingButton(bool val) async {
    showFloatingButton = val;
    _updateState();

    if (val) {
      if (!await FlutterOverlayWindow.isPermissionGranted()) {
        await FlutterOverlayWindow.requestPermission();
      }
      _startFileWatcher();
      await _ensureOverlayShown();
    } else if (!isRecording) {
      FlutterOverlayWindow.closeOverlay();
      _fileWatcherTimer?.cancel();
    }
  }

  void _updateState({bool? recording, bool? paused}) {
    if (recording != null) isRecording = recording;
    if (paused != null) isPaused = paused;
    notifyListeners();

    FlutterOverlayWindow.shareData({
      'time': isRecording ? timerText : "00:00",
      'isPaused': isPaused,
      'isRecording': isRecording,
    }).catchError((e) => log("ShareData Error: $e"));
  }

  Map<String, dynamic> _notifyStopError(String msg) {
    final res = {"success": false, "message": msg};
    _stopResultController.add(res);
    return res;
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isRecording || isPaused) return;
      _seconds++;
      _updateState();
    });
  }

  void _startFileWatcher() {
    _fileWatcherTimer?.cancel();
    if (_cmdFile.existsSync()) _cmdFile.deleteSync(recursive: true);

    _fileWatcherTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!isRecording && !showFloatingButton) {
        _fileWatcherTimer?.cancel();
        return;
      }
      if (!_cmdFile.existsSync()) return;

      try {
        final cmd = _cmdFile.readAsStringSync().trim();
        if (cmd.isNotEmpty) {
          _cmdFile.deleteSync();
          _handleCommand(cmd);
        }
      } catch (e) {
        log("File watcher error: $e");
      }
    });
  }

  void _handleCommand(String cmd) {
    switch (cmd) {
      case "stop":
        if (isRecording) stopRecording();
        break;
      case "start":
        if (!isRecording) startRecording();
        break;
      case "pause":
        if (isRecording && !isPaused) _updateState(paused: true);
        break;
      case "resume":
        if (isRecording && isPaused) _updateState(paused: false);
        break;
    }
  }

  Future<void> _ensureOverlayShown() async {
    if (!await FlutterOverlayWindow.isPermissionGranted()) return;
    if (!await FlutterOverlayWindow.isActive()) {
      await FlutterOverlayWindow.showOverlay(
        enableDrag: true,
        overlayTitle: "REC",
        alignment: OverlayAlignment.centerRight,
        width: 600,
        height: 120,
        visibility: NotificationVisibility.visibilitySecret,
      );
    }
  }

  Future<bool> _waitFileStable(File f) async {
    int sameCount = 0, lastLen = -1;
    for (int i = 0; i < 20; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (!await f.exists()) continue;
      final len = await f.length();
      if (len == lastLen && len > 0) {
        if (++sameCount >= 3) return true;
      } else {
        sameCount = 0;
        lastLen = len;
      }
    }
    return false;
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.microphone,
      Permission.notification,
      Permission.systemAlertWindow,
      Permission.storage,
      Permission.manageExternalStorage,
      if (Platform.isAndroid) ...[
        Permission.photos,
        Permission.videos,
        Permission.audio,
      ],
    ].request();
  }

  void _initNotifications() {
    AwesomeNotifications().initialize(null, [
      NotificationChannel(
        channelKey: 'recorder_channel',
        channelName: 'Recording Status',
        channelDescription: 'Control recording state',
        defaultColor: Colors.red,
        importance: NotificationImportance.High,
        locked: true,
        onlyAlertOnce: true,
      ),
    ], debug: true);
    AwesomeNotifications().setListeners(
      onActionReceivedMethod: onActionReceivedMethod,
    );
  }

  void _setupQuickActions() {
    const QuickActions().initialize((type) {
      if (type == 'start_recording') {
        Future.delayed(const Duration(milliseconds: 500), () {
          if (!isRecording) startRecording();
        });
      }
    });
    const QuickActions().setShortcutItems([
      const ShortcutItem(
        type: 'start_recording',
        localizedTitle: 'เริ่มอัดทันที',
        icon: 'ic_launcher',
      ),
    ]);
  }
}
