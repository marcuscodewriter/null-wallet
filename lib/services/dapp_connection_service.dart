import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/logger.dart';

class DAppConnection {
  final String url;
  final String name;
  final String? icon;
  final DateTime connectedAt;
  final String walletAddress;

  DAppConnection({
    required this.url,
    required this.name,
    this.icon,
    required this.connectedAt,
    required this.walletAddress,
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'name': name,
        'icon': icon,
        'connectedAt': connectedAt.toIso8601String(),
        'walletAddress': walletAddress,
      };

  factory DAppConnection.fromJson(Map<String, dynamic> json) => DAppConnection(
        url: json['url'],
        name: json['name'],
        icon: json['icon'],
        connectedAt: DateTime.parse(json['connectedAt']),
        walletAddress: json['walletAddress'],
      );
}

class DAppConnectionService with ChangeNotifier {
  final List<DAppConnection> _connections = [];
  static const String _storageKey = 'dapp_connections';

  List<DAppConnection> get connections => List.unmodifiable(_connections);

  // Initialize and load connections
  Future<void> initialize() async {
    await _loadConnections();
  }

  Future<void> _loadConnections() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final connectionsJson = prefs.getString(_storageKey);

      if (connectionsJson != null) {
        final List<dynamic> connectionsList = json.decode(connectionsJson);
        _connections.clear();
        _connections.addAll(
          connectionsList.map((c) => DAppConnection.fromJson(c)).toList(),
        );
        notifyListeners();
      }
    } catch (e) {
      logError('Error loading connections: $e');
    }
  }

  Future<void> _saveConnections() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final connectionsJson = json.encode(
        _connections.map((c) => c.toJson()).toList(),
      );
      await prefs.setString(_storageKey, connectionsJson);
    } catch (e) {
      logError('Error saving connections: $e');
    }
  }

  bool isConnected(String url) {
    return _connections
        .any((conn) => _normalizeUrl(conn.url) == _normalizeUrl(url));
  }

  DAppConnection? getConnection(String url) {
    try {
      return _connections.firstWhere(
        (conn) => _normalizeUrl(conn.url) == _normalizeUrl(url),
      );
    } catch (e) {
      return null;
    }
  }

  Future<void> addConnection(DAppConnection connection) async {
    // Remove existing connection for this URL
    _connections.removeWhere(
      (conn) => _normalizeUrl(conn.url) == _normalizeUrl(connection.url),
    );
    _connections.add(connection);
    await _saveConnections();
    notifyListeners();
  }

  Future<void> removeConnection(String url) async {
    _connections.removeWhere(
      (conn) => _normalizeUrl(conn.url) == _normalizeUrl(url),
    );
    await _saveConnections();
    notifyListeners();
  }

  Future<void> clearAll() async {
    _connections.clear();
    await _saveConnections();
    notifyListeners();
  }

  String _normalizeUrl(String url) {
    try {
      String cleanUrl = url;
      if (!cleanUrl.startsWith('http')) {
        cleanUrl = 'https://$cleanUrl';
      }
      final uri = Uri.parse(cleanUrl);
      return uri.host.toLowerCase();
    } catch (e) {
      // Fallback for non-standard URLs
      return url
          .replaceAll(RegExp(r'https?://'), '')
          .replaceAll(RegExp(r'/$'), '')
          .toLowerCase();
    }
  }
}
