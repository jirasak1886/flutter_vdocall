import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

class OverlayControlBar extends StatefulWidget {
  const OverlayControlBar({super.key});

  @override
  State<OverlayControlBar> createState() => _OverlayControlBarState();
}

class _OverlayControlBarState extends State<OverlayControlBar>
    with SingleTickerProviderStateMixin {
  String _time = "00:00";
  bool _isPaused = false;
  bool _isRecording = false;
  bool _isProcessing = false;
  bool _isMinimized = false;

  late AnimationController _blinkController;
  late Animation<double> _blinkAnimation;
  StreamSubscription? _dataSubscription;

  @override
  void initState() {
    super.initState();
    _setupAnimation();
    _setupDataListener();
  }

  void _setupAnimation() {
    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _blinkAnimation = Tween<double>(begin: 0.2, end: 1.0).animate(
      CurvedAnimation(parent: _blinkController, curve: Curves.easeInOut),
    );
  }

  void _setupDataListener() {
    _dataSubscription = FlutterOverlayWindow.overlayListener.listen((data) {
      if (data is! Map || !mounted) return;

      setState(() {
        if (data.containsKey('time')) {
          _time = (data['time'] ?? "00:00").toString();
        }
        if (data.containsKey('isPaused')) _isPaused = data['isPaused'] == true;
        if (data.containsKey('isRecording')) {
          _isRecording = data['isRecording'] == true;
          if (!_isRecording) {
            _isProcessing = false;
            _isMinimized = false;
          }
        }
      });

      _updateAnimation();
    });
  }

  void _updateAnimation() {
    if (_isPaused) {
      _blinkController.stop();
    } else if (_isRecording) {
      if (!_blinkController.isAnimating) {
        _blinkController.repeat(reverse: true);
      }
    } else {
      _blinkController.stop();
    }
  }

  void _toggleMinimize() {
    setState(() {
      _isMinimized = !_isMinimized;
    });
  }

  @override
  void dispose() {
    _dataSubscription?.cancel();
    _blinkController.dispose();
    super.dispose();
  }

  Future<void> _send(String cmd) async {
    HapticFeedback.mediumImpact();

    try {
      final cmdFile = File('${Directory.systemTemp.path}/overlay_command.txt');
      debugPrint("📤 Sending command: $cmd");
      await cmdFile.writeAsString(cmd);
      if (!_isProcessing) {
        setState(() => _isProcessing = true);
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted && _isProcessing) {
            debugPrint("⏱️ Processing timeout, reset");
            setState(() => _isProcessing = false);
          }
        });
      }
    } catch (e) {
      debugPrint("❌ Error sending command: $e");
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: _isRecording
              ? (_isMinimized ? _buildMinimizedButton() : _buildRecordingBar())
              : _buildIdleButton(),
        ),
      ),
    );
  }

  Widget _buildMinimizedButton() {
    return GestureDetector(
      onTap: _toggleMinimize,
      child: Container(
        key: const ValueKey("minimized"),
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: const Color.fromARGB(255, 42, 42, 42).withOpacity(0.3),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white54, width: 2),
        ),
        child: const Icon(Icons.visibility, color: Colors.white, size: 24),
      ),
    );
  }

  Widget _buildIdleButton() {
    return GestureDetector(
      onTap: _isProcessing ? null : () => _send("start"),
      child: Opacity(
        opacity: 1.0,
        child: Container(
          key: const ValueKey("idle"),
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: const Color(0xFFE53935),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.2),
                blurRadius: 10,
                spreadRadius: 2,
              ),
            ],
          ),
          child: _isProcessing
              ? const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 3,
                  ),
                )
              : const Icon(
                  Icons.videocam_rounded,
                  color: Colors.white,
                  size: 25,
                ),
        ),
      ),
    );
  }

  Widget _buildRecordingBar() {
    return LayoutBuilder(
      builder: (context, c) {
        final veryNarrow = c.maxWidth < 180;

        return Container(
          key: const ValueKey("recording"),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF212121).withOpacity(0.90),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: Colors.white.withOpacity(0.15)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.4),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _toggleMinimize,
                child: Padding(
                  padding: const EdgeInsets.only(right: 8.0),
                  child: Icon(
                    Icons.visibility_off,
                    color: Colors.white.withOpacity(0.7),
                    size: 20,
                  ),
                ),
              ),

              _buildStatusLight(),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _time,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),

              if (!veryNarrow) ...[
                const SizedBox(width: 10),
                Container(width: 1, height: 18, color: Colors.white24),
                const SizedBox(width: 6),
              ] else ...[
                const SizedBox(width: 6),
              ],

              _controlBtn(
                icon: _isPaused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded,
                bgColor: _isPaused
                    ? const Color.fromARGB(255, 255, 145, 0)
                    : Colors.white.withOpacity(0.15),
                iconColor: _isPaused ? Colors.black87 : Colors.white,
                enabled: !_isProcessing,
                onTap: () => _send(_isPaused ? "resume" : "pause"),
              ),
              const SizedBox(width: 6),
              _controlBtn(
                icon: Icons.stop_rounded,
                bgColor: const Color(0xFFEF5350),
                iconColor: Colors.white,
                enabled: !_isProcessing,
                onTap: () => _send("stop"),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatusLight() {
    return AnimatedBuilder(
      animation: _blinkAnimation,
      builder: (context, child) {
        return Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _isPaused
                ? Colors.amber
                : Colors.redAccent.withOpacity(_blinkAnimation.value),
            boxShadow: _isPaused
                ? []
                : [
                    BoxShadow(
                      color: Colors.redAccent.withOpacity(
                        _blinkAnimation.value * 0.6,
                      ),
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
          ),
        );
      },
    );
  }

  Widget _controlBtn({
    required IconData icon,
    required Color bgColor,
    required Color iconColor,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(12),
          child: Ink(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 22),
          ),
        ),
      ),
    );
  }
}
