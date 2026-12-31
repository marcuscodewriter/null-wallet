import '../models/token.dart';

class ScreenshotStaging {
  static const String demoWalletName = 'Main Vault';
  static const String demoAddress =
      '7xKXtg2CW87d97TXJSDpbD5jBkheTqA83TZRuJosgAsU';
  static const String demoWalletId = 'demo-wallet-001';

  static List<Token> getDemoTokens() {
    return [
      Token(
        symbol: 'SOL',
        name: 'Solana',
        publicBalance: 18.247,
        privateBalance: 6.31,
        priceUsd: 172.34,
        priceChange24h: 4.27,
        marketCap: 84200000000,
        mintAddress: 'So11111111111111111111111111111111111111112',
        decimals: 9,
        logoUrl:
            'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/So11111111111111111111111111111111111111112/logo.png',
      ),
      Token(
        symbol: 'NULL',
        name: 'NullTrace',
        publicBalance: 843242.50,
        privateBalance: 2345236.00,
        priceUsd: 0.00088,
        priceChange24h: 6.78,
        marketCap: 888000,
        mintAddress: '48eKhwwadm7LJ57msuDYdq36CXx23Ratdbu74Pa1NULL',
        decimals: 6,
        logoUrl:
            'https://cdn.dexscreener.com/cms/images/4c6a29dcbee0894c60a640c6877bf0733426f61f49e82acdf0d772e5154d8b73?width=800&height=800&quality=90',
      ),
      Token(
        symbol: 'OIIAOIIA',
        name: 'spinning cat',
        publicBalance: 121342.5,
        privateBalance: 2414324.0,
        priceUsd: 0.0005,
        priceChange24h: 3.33,
        marketCap: 500000,
        mintAddress: 'VaxZxmFXV8tmsd72hUn22ex6GFzZ5uq9DVJ5wA5pump',
        decimals: 6,
        logoUrl:
            'https://cdn.dexscreener.com/cms/images/241a49c5bb709450c8ca13fe3be9d9302089dace73a583867ea1eb3f4b0dcc9b?width=800&height=800&quality=90',
      ),
      Token(
        symbol: 'JUP',
        name: 'Jupiter',
        publicBalance: 3240.0,
        privateBalance: 1980.0,
        priceUsd: 0.14,
        priceChange24h: 0.83,
        marketCap: 464100000,
        mintAddress: 'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
        decimals: 6,
        logoUrl: 'https://static.jup.ag/jup/icon.png',
      ),
      Token(
        symbol: 'RAY',
        name: 'Raydium',
        publicBalance: 82.4,
        privateBalance: 41.6,
        priceUsd: 3.42,
        priceChange24h: -0.87,
        marketCap: 906000000,
        mintAddress: '4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R',
        decimals: 6,
        logoUrl:
            'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R/logo.png',
      ),
      Token(
        symbol: 'USDC',
        name: 'USD Coin',
        publicBalance: 142.50,
        privateBalance: 220.00,
        priceUsd: 1.0,
        priceChange24h: 0.01,
        marketCap: 44800000000,
        mintAddress: 'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v',
        decimals: 6,
        logoUrl:
            'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v/logo.png',
      ),
      Token(
        symbol: 'BONK',
        name: 'Bonk',
        publicBalance: 10500000.0,
        privateBalance: 4800000.0,
        priceUsd: 0.0000248,
        priceChange24h: 12.34,
        marketCap: 1720000000,
        mintAddress: 'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263',
        decimals: 5,
        logoUrl:
            'https://arweave.net/hQiPZOsRZXGXBJd_82PhVdlM_hACsT_q6wqwf5cSY7I',
      ),
    ];
  }

  static Map<String, dynamic> getDemoWallet() {
    return {
      'id': demoWalletId,
      'name': demoWalletName,
      'publicKey': demoAddress,
    };
  }

  static List<Map<String, dynamic>> getDemoWalletsList() {
    return [getDemoWallet()];
  }
}
