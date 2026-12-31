class SolConstants {
  SolConstants._();

  static const String solMintAddress =
      'So11111111111111111111111111111111111111112';

  static const String wrappedSolMint =
      'So11111111111111111111111111111111111111112';

  static const int lamportsPerSol = 1000000000;

  static const int solDecimals = 9;

  /// Minimum SOL to keep for gas (rent-exempt + fee buffer)
  static const double gasReserveSol = 0.01;
}
