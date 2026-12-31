import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../models/simulation_change.dart';
import 'gradient_button.dart';

class SignSheet extends StatelessWidget {
  final String type;
  final String title;
  final String details;
  final List<SimulationChange>? changes;

  const SignSheet({
    super.key,
    required this.type,
    required this.title,
    required this.details,
    this.changes,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: changes != null
          ? BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75)
          : null,
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 32, 28, 32).withAlpha(255),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.transparent),
        boxShadow: [
          BoxShadow(
            color: AppTheme.deepSpace.withValues(alpha: 0.2),
            blurRadius: 20,
            spreadRadius: 5,
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.neonPurple.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: AppTheme.neonPurple.withValues(alpha: 0.3)),
                    ),
                    child: const Icon(Icons.security_rounded,
                        color: AppTheme.neonPurple, size: 24),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Sign $type',
                            style: AppTheme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                shadows: [
                                  Shadow(
                                      color: AppTheme.neonPurple
                                          .withValues(alpha: 0.5),
                                      blurRadius: 8)
                                ])),
                        const SizedBox(height: 4),
                        Text(title,
                            style: AppTheme.textTheme.bodyMedium?.copyWith(
                                color:
                                    AppTheme.textGrey.withValues(alpha: 0.8))),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              if (changes != null)
                Flexible(
                  fit: FlexFit.loose,
                  child: Builder(builder: (context) {
                    final Map<String, List<SimulationChange>> grouped = {};
                    for (var c in changes!) {
                      if (!grouped.containsKey(c.address)) {
                        grouped[c.address] = [];
                      }
                      grouped[c.address]!.add(c);
                    }

                    final sortedKeys = grouped.keys.toList();
                    sortedKeys.sort((a, b) {
                      final isMeA = grouped[a]!.first.isMe;
                      final isMeB = grouped[b]!.first.isMe;
                      if (isMeA) return -1;
                      if (isMeB) return 1;
                      return 0;
                    });

                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: AppTheme.neonPurple.withValues(alpha: 0.2)),
                      ),
                      padding: const EdgeInsets.symmetric(
                          vertical: 8, horizontal: 16),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: sortedKeys.length,
                        separatorBuilder: (context, index) => Divider(
                            color: Colors.white.withValues(alpha: 0.05),
                            height: 1),
                        itemBuilder: (context, index) {
                          final address = sortedKeys[index];
                          final groupChanges = grouped[address]!;
                          final isMe = groupChanges.first.isMe;

                          return Padding(
                            padding: EdgeInsets.fromLTRB(0, 16, 0,
                                index == sortedKeys.length - 1 ? 0 : 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width:
                                      MediaQuery.of(context).size.width * 0.33,
                                  child: Text(
                                    "${address.substring(0, 4)}...${address.substring(address.length - 4)}",
                                    style: TextStyle(
                                        letterSpacing: 1.5,
                                        color: isMe
                                            ? AppTheme.neonPurple
                                            : AppTheme.textGrey
                                                .withValues(alpha: 0.8),
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        height: 1.5),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: groupChanges.map((change) {
                                      final isPositive = change.change >= 0;
                                      final color = isPositive
                                          ? const Color(0xFF00C853)
                                          : const Color(0xFFD32F2F);

                                      final absChange = change.change.abs();
                                      final NumberFormat formatter;
                                      if (absChange < 1) {
                                        formatter = NumberFormat(
                                            "#,##0.000000000", "en_US");
                                      } else {
                                        formatter =
                                            NumberFormat("#,##0.###", "en_US");
                                      }

                                      String formattedAmount =
                                          formatter.format(absChange);
                                      if (formattedAmount.contains('.')) {
                                        formattedAmount = formattedAmount
                                            .replaceAll(RegExp(r"0*$"), "")
                                            .replaceAll(RegExp(r"\.$"), "");
                                      }

                                      final text =
                                          "${isPositive ? '+' : '-'}$formattedAmount ${change.symbol ?? 'SOL'}";

                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 4.0),
                                        child: Text(
                                          text,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                              color: color,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.5),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                )
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  }),
                )
              else
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: AppTheme.neonPurple.withValues(alpha: 0.2)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Details',
                          style: TextStyle(
                              color: AppTheme.textGrey.withValues(alpha: 0.7),
                              fontSize: 14,
                              fontWeight: FontWeight.bold)),
                      const SizedBox(height: 12),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: SingleChildScrollView(
                          child: Text(details,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                  height: 1.6)),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 32),
              // Buttons
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: Colors.white.withValues(alpha: 0.05),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(
                                color: Colors.white.withValues(alpha: 0.1))),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GradientButton(
                      text: 'Approve',
                      isGlass: true,
                      onPressed: () => Navigator.pop(context, true),
                      // gradient: AppTheme.primaryGradient,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
