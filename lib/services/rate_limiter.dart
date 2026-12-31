import 'dart:async';
import 'dart:math';

enum RateLimitType {
  rpc, // Standard RPC calls (getBalance, getTokenAccounts)
  das, // Digital Asset Standard (getAsset, getCompressed...)
  sending, // Transaction submission
}

class HeliusPlan {
  final int rpcLimit;
  final int dasLimit;
  final int sendingLimit;

  const HeliusPlan({
    required this.rpcLimit,
    required this.dasLimit,
    required this.sendingLimit,
  });

  static const HeliusPlan free =
      HeliusPlan(rpcLimit: 10, dasLimit: 2, sendingLimit: 1);
  static const HeliusPlan developer =
      HeliusPlan(rpcLimit: 50, dasLimit: 10, sendingLimit: 5);
  static const HeliusPlan business =
      HeliusPlan(rpcLimit: 200, dasLimit: 50, sendingLimit: 50);
}

class RateLimiter {
  final HeliusPlan plan;

  // Token buckets: Current tokens available
  double _rpcTokens;
  double _dasTokens;
  double _sendingTokens;

  // Timestamps for last refill
  int _lastRefillParams;

  RateLimiter({this.plan = HeliusPlan.developer})
      : _rpcTokens = plan.rpcLimit.toDouble(),
        _dasTokens = plan.dasLimit.toDouble(),
        _sendingTokens = plan.sendingLimit.toDouble(),
        _lastRefillParams = DateTime.now().millisecondsSinceEpoch;

  /// Consumes a token from the specified bucket.
  /// If tokens are available, returns immediately.
  /// If not, waits until a token is available.
  Future<void> consume(RateLimitType type, {int cost = 1}) async {
    while (true) {
      _refill();

      double currentTokens;
      double limit;

      switch (type) {
        case RateLimitType.rpc:
          currentTokens = _rpcTokens;
          limit = plan.rpcLimit.toDouble();
          break;
        case RateLimitType.das:
          currentTokens = _dasTokens;
          limit = plan.dasLimit.toDouble();
          break;
        case RateLimitType.sending:
          currentTokens = _sendingTokens;
          limit = plan.sendingLimit.toDouble();
          break;
      }

      if (currentTokens >= cost) {
        // Sufficient tokens, consume and return
        switch (type) {
          case RateLimitType.rpc:
            _rpcTokens -= cost;
            break;
          case RateLimitType.das:
            _dasTokens -= cost;
            break;
          case RateLimitType.sending:
            _sendingTokens -= cost;
            break;
        }
        return;
      } else {
        // Not enough tokens, calculate wait time
        // We replenish 'rate' tokens per second.
        // Missing tokens = cost - currentTokens
        // Time to wait = missing / limit (since limit is per second)
        // Actually, simpler: just wait a fraction of a second and retry.
        // For rate R, 1 token takes 1000/R ms.

        final double rate = limit; // Tokens per second
        if (rate <= 0) {
          await Future.delayed(const Duration(seconds: 1)); // Failsafe
          continue;
        }

        final double missing = cost - currentTokens;
        // Wait for enough tokens to regenerate.
        // 1 sec = 'rate' tokens.
        // X sec = 'missing' tokens -> X = missing / rate.
        final int waitMs = ((missing / rate) * 1000).ceil();

        // Wait at least a small amount to avoid busy loops, maximum 1 sec at a time
        final int finalWait = max(10, min(waitMs, 1000));

        await Future.delayed(Duration(milliseconds: finalWait));
      }
    }
  }

  void _refill() {
    final int now = DateTime.now().millisecondsSinceEpoch;
    final int deltaMs = now - _lastRefillParams;

    if (deltaMs <= 0) return;

    final double deltaSec = deltaMs / 1000.0;

    // Refill buckets
    _rpcTokens =
        min(plan.rpcLimit.toDouble(), _rpcTokens + (plan.rpcLimit * deltaSec));
    _dasTokens =
        min(plan.dasLimit.toDouble(), _dasTokens + (plan.dasLimit * deltaSec));
    _sendingTokens = min(plan.sendingLimit.toDouble(),
        _sendingTokens + (plan.sendingLimit * deltaSec));

    _lastRefillParams = now;
  }
}
