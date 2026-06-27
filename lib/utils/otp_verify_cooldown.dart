import 'dart:async';

/// Countdown timer for OTP verify cooldown (backend returns retry_after on HTTP 429).
class OtpVerifyCooldown {
  OtpVerifyCooldown(this.onTick);

  final void Function(int secondsRemaining) onTick;

  Timer? _timer;
  int _seconds = 0;

  int get secondsRemaining => _seconds;

  bool get isActive => _seconds > 0;

  void start([int seconds = 10]) {
    _timer?.cancel();
    _seconds = seconds.clamp(1, 3600);
    onTick(_seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_seconds <= 1) {
        stop();
      } else {
        _seconds--;
        onTick(_seconds);
      }
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _seconds = 0;
    onTick(0);
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
