import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/monitoring_protocol.dart';

/// Repository for managing monitoring protocols
class ProtocolRepository {
  static const String _keyCurrentProtocol = 'current_protocol';
  static const String _keyProtocolHistory = 'protocol_history';
  static const String _keySavedProtocols = 'saved_protocols';

  /// Get current active protocol
  Future<MonitoringProtocol?> getCurrentProtocol() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonString = prefs.getString(_keyCurrentProtocol);
      
      if (jsonString == null) {
        // Return default protocol if none exists
        return MonitoringProtocol.defaultProtocol();
      }

      final json = jsonDecode(jsonString) as Map<String, dynamic>;
      return MonitoringProtocol.fromJson(json);
    } catch (e) {
      print('❌ [Protocol Repository] Error loading current protocol: $e');
      return null;
    }
  }

  /// Save protocol as current
  Future<bool> saveCurrentProtocol(MonitoringProtocol protocol) async {
    try {
      // Validate before saving
      final validationError = protocol.validate();
      if (validationError != null) {
        print('❌ [Protocol Repository] Validation failed: $validationError');
        return false;
      }

      final prefs = await SharedPreferences.getInstance();
      
      // Add to history before updating
      await _addToHistory(protocol);
      
      // Save current protocol
      final jsonString = jsonEncode(protocol.toJson());
      await prefs.setString(_keyCurrentProtocol, jsonString);
      
      print('✅ [Protocol Repository] Saved current protocol: ${protocol.name}');
      return true;
    } catch (e) {
      print('❌ [Protocol Repository] Error saving protocol: $e');
      return false;
    }
  }

  /// Add protocol to history
  Future<void> _addToHistory(MonitoringProtocol protocol) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getStringList(_keyProtocolHistory) ?? [];
      
      // Add new entry
      final entry = {
        'protocol': protocol.toJson(),
        'savedAt': DateTime.now().toIso8601String(),
      };
      
      historyJson.add(jsonEncode(entry));
      
      // Keep only last 10 entries
      if (historyJson.length > 10) {
        historyJson.removeAt(0);
      }
      
      await prefs.setStringList(_keyProtocolHistory, historyJson);
    } catch (e) {
      print('⚠️ [Protocol Repository] Error adding to history: $e');
    }
  }

  /// Get protocol history
  Future<List<Map<String, dynamic>>> getProtocolHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getStringList(_keyProtocolHistory) ?? [];
      
      return historyJson.map((entry) {
        return jsonDecode(entry) as Map<String, dynamic>;
      }).toList();
    } catch (e) {
      print('❌ [Protocol Repository] Error loading history: $e');
      return [];
    }
  }

  /// Save a named protocol template
  Future<bool> saveProtocolTemplate(String name, MonitoringProtocol protocol) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedProtocolsJson = prefs.getString(_keySavedProtocols) ?? '{}';
      final savedProtocols = jsonDecode(savedProtocolsJson) as Map<String, dynamic>;
      
      savedProtocols[name] = protocol.toJson();
      
      await prefs.setString(_keySavedProtocols, jsonEncode(savedProtocols));
      print('✅ [Protocol Repository] Saved template: $name');
      return true;
    } catch (e) {
      print('❌ [Protocol Repository] Error saving template: $e');
      return false;
    }
  }

  /// Get all saved protocol templates
  Future<Map<String, MonitoringProtocol>> getSavedTemplates() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedProtocolsJson = prefs.getString(_keySavedProtocols) ?? '{}';
      final savedProtocols = jsonDecode(savedProtocolsJson) as Map<String, dynamic>;
      
      final Map<String, MonitoringProtocol> templates = {};
      savedProtocols.forEach((name, json) {
        try {
          templates[name] = MonitoringProtocol.fromJson(json as Map<String, dynamic>);
        } catch (e) {
          print('⚠️ [Protocol Repository] Error parsing template $name: $e');
        }
      });
      
      return templates;
    } catch (e) {
      print('❌ [Protocol Repository] Error loading templates: $e');
      return {};
    }
  }

  /// Delete a saved template
  Future<bool> deleteTemplate(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedProtocolsJson = prefs.getString(_keySavedProtocols) ?? '{}';
      final savedProtocols = jsonDecode(savedProtocolsJson) as Map<String, dynamic>;
      
      savedProtocols.remove(name);
      
      await prefs.setString(_keySavedProtocols, jsonEncode(savedProtocols));
      print('🗑️ [Protocol Repository] Deleted template: $name');
      return true;
    } catch (e) {
      print('❌ [Protocol Repository] Error deleting template: $e');
      return false;
    }
  }

  /// Clear all data
  Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyCurrentProtocol);
      await prefs.remove(_keyProtocolHistory);
      await prefs.remove(_keySavedProtocols);
      print('🗑️ [Protocol Repository] Cleared all data');
    } catch (e) {
      print('❌ [Protocol Repository] Error clearing data: $e');
    }
  }

  /// Get preset protocols
  List<MonitoringProtocol> getPresets() {
    return [
      MonitoringProtocol.defaultProtocol(),
      MonitoringProtocol.elderlyProtocol(),
      MonitoringProtocol.heartConditionProtocol(),
    ];
  }
}
