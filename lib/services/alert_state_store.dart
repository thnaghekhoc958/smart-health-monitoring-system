import 'dart:async';

/// Global store for alert cooldowns (Singleton)
class AlertStateStore {
  // Singleton pattern
  static final AlertStateStore _instance = AlertStateStore._internal();
  factory AlertStateStore() => _instance;
  AlertStateStore._internal();

  // Map to store last trigger time for each alert key
  // Key format: "ALERT_TYPE" (e.g., "HR_HIGH", "SPO2_LOW")
  final Map<String, DateTime> _lastTriggerTimes = {};

  // Default cooldown: 15 minutes
  static const Duration defaultCooldown = Duration(minutes: 15);

  /// Check if an alert can be triggered based on cooldown
  bool canTrigger(String alertKey, {Duration cooldown = defaultCooldown}) {
    final lastTime = _lastTriggerTimes[alertKey];
    if (lastTime == null) {
      return true; // Never triggered before
    }
    
    final now = DateTime.now();
    if (now.difference(lastTime) >= cooldown) {
      return true; // Cooldown expired
    }
    
    return false; // In cooldown
  }

  /// Record a trigger event
  void recordTrigger(String alertKey) {
    _lastTriggerTimes[alertKey] = DateTime.now();
  }

  /// Clear history (for testing or reset)
  void clear() {
    _lastTriggerTimes.clear();
  }
}
