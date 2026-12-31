import 'package:shared_preferences/shared_preferences.dart';

class WatchlistService {
  static const String _watchlistKey = 'token_watchlist';

  // Get watchlist mint addresses
  Future<List<String>> getWatchlist() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_watchlistKey) ?? [];
  }

  // Add token to watchlist
  Future<void> addToken(String mintAddress) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_watchlistKey) ?? [];
    if (!list.contains(mintAddress)) {
      list.add(mintAddress);
      await prefs.setStringList(_watchlistKey, list);
    }
  }

  // Remove token from watchlist
  Future<void> removeToken(String mintAddress) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_watchlistKey) ?? [];
    if (list.contains(mintAddress)) {
      list.remove(mintAddress);
      await prefs.setStringList(_watchlistKey, list);
    }
  }

  // Check if token is watched
  Future<bool> isWatched(String mintAddress) async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(_watchlistKey) ?? [];
    return list.contains(mintAddress);
  }
}
