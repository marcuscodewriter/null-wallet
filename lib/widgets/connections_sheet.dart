import 'package:flutter/material.dart';
import 'package:null_wallet/config/theme.dart';
import 'package:null_wallet/services/wallet_connect_service.dart';
import 'package:null_wallet/widgets/gradient_button.dart';
import 'package:reown_walletkit/reown_walletkit.dart';
import 'package:provider/provider.dart';
import 'package:null_wallet/services/app_state_provider.dart';

class ConnectionsSheet extends StatelessWidget {
  const ConnectionsSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    final activeAddress = provider.activeAddress;

    return ValueListenableBuilder<List<SessionData>>(
      valueListenable: WalletConnectService().activeSessions,
      builder: (context, allSessions, child) {
        final activeSessions = activeAddress == null
            ? <SessionData>[]
            : allSessions
                .where((s) => WalletConnectService()
                    .isSessionForAddress(s, activeAddress))
                .toList();

        return Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF0F0F1F).withValues(alpha: 0.95),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.1),
                blurRadius: 30,
                offset: const Offset(0, -10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.textGrey.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Connected Apps',
                    style: AppTheme.textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  if (activeSessions.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        // final shouldDisconnect = await showDialog<bool>(
                        //   context: context,
                        //   builder: (context) => AlertDialog(
                        //     backgroundColor: const Color(0xFF1E1E2E),
                        //     title: const Text('Disconnect All?',
                        //         style: TextStyle(color: Colors.white)),
                        //     content: const Text(
                        //       'Are you sure you want to disconnect all active sessions for this wallet?',
                        //       style: TextStyle(color: Colors.white70),
                        //     ),
                        //     actions: [
                        //       TextButton(
                        //         onPressed: () => Navigator.pop(context, false),
                        //         child: const Text('Cancel',
                        //             style: TextStyle(color: Colors.grey)),
                        //       ),
                        //       TextButton(
                        //         onPressed: () => Navigator.pop(context, true),
                        //         child: const Text('Disconnect',
                        //             style: TextStyle(color: Colors.redAccent)),
                        //       ),
                        //     ],
                        //   ),
                        // );

                        // if (shouldDisconnect == true) {
                        final topics =
                            activeSessions.map((s) => s.topic).toList();
                        await WalletConnectService().disconnectSessions(topics);
                        // }
                      },
                      child: const Text(
                        'Disconnect All',
                        style: TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              if (activeSessions.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Icon(
                          Icons.link_off_rounded,
                          size: 48,
                          color: AppTheme.textGrey.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No active connections',
                          style: AppTheme.textTheme.bodyMedium?.copyWith(
                            color: AppTheme.textGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: activeSessions.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final session = activeSessions[index];
                    final meta = session.peer.metadata;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.03),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.glassBorder),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: AppTheme.glassBorder
                                      .withValues(alpha: 0.1)),
                            ),
                            child: meta.icons.isNotEmpty
                                ? Image.network(
                                    meta.icons.first,
                                    width: 32,
                                    height: 32,
                                    errorBuilder: (_, __, ___) => const Icon(
                                        Icons.language,
                                        color: Colors.white),
                                  )
                                : const Icon(Icons.language,
                                    color: Colors.white),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta.name,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  meta.url,
                                  style: const TextStyle(
                                      color: AppTheme.textGrey, fontSize: 12),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () async {
                              await WalletConnectService()
                                  .disconnectSession(session.topic);
                            },
                            icon: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded,
                                  size: 16, color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: GradientButton(
                  text: 'Done',
                  onPressed: () => Navigator.pop(context),
                  isGlass: true,
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }
}
