import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../services/app_state_provider.dart';
import '../services/jupiter_token_service.dart';
import '../widgets/custom_text_field.dart';

class TokenSearchScreen extends StatefulWidget {
  const TokenSearchScreen({super.key});

  @override
  State<TokenSearchScreen> createState() => _TokenSearchScreenState();
}

class _TokenSearchScreenState extends State<TokenSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  final JupiterTokenService _jupiterService = JupiterTokenService();
  List<JupiterToken> _searchResults = [];
  bool _isSearchingApi = false;
  Timer? _debounce;

  @override
  void dispose() {
    _searchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (query.isNotEmpty) {
        _performSearch(query);
      } else {
        setState(() {
          _searchResults = [];
          _isSearchingApi = false;
        });
      }
    });
  }

  Future<void> _performSearch(String query) async {
    setState(() {
      _isSearchingApi = true;
    });

    try {
      final results = await _jupiterService.searchTokens(query);
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearchingApi = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSearchingApi = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.darkTheme.scaffoldBackgroundColor,
      body: Container(
        decoration: const BoxDecoration(
          gradient: AppTheme.glassGradient,
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              _buildSearchBar(),
              Expanded(
                child: _buildSearchResults(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: 8),
          Text(
            'Add Token',
            style: AppTheme.textTheme.displayMedium?.copyWith(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: CustomTextField(
        controller: _searchController,
        hintText: 'Search DEX Tokens...',
        prefixIcon: Icons.search,
        onChanged: _onSearchChanged,
        // autofocus: true,
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isSearchingApi) {
      return const Center(
        child: CircularProgressIndicator(color: AppTheme.neonPurple),
      );
    }

    if (_searchResults.isEmpty) {
      if (_searchController.text.isNotEmpty) {
        return Center(
          child: Text(
            'No tokens found',
            style: AppTheme.textTheme.bodyLarge
                ?.copyWith(color: AppTheme.textGrey),
          ),
        );
      } else {
        return Center(
          child: Text(
            'Type to search...',
            style: AppTheme.textTheme.bodyLarge
                ?.copyWith(color: AppTheme.textGrey.withValues(alpha: 0.5)),
          ),
        );
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _searchResults.length,
      itemBuilder: (context, index) {
        final jupiterToken = _searchResults[index];
        final isWatched =
            Provider.of<AppStateProvider>(context).isWatched(jupiterToken.id);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: AppTheme.spaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: ListTile(
            leading: CircleAvatar(
              backgroundImage: NetworkImage(jupiterToken.icon),
              backgroundColor: AppTheme.darkTheme.scaffoldBackgroundColor,
              onBackgroundImageError: (_, __) {},
              child: null,
            ),
            title: Text(
              jupiterToken.name,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
            subtitle: Row(
              children: [
                Text(
                  jupiterToken.symbol,
                  style: const TextStyle(color: AppTheme.textGrey),
                ),
                const SizedBox(width: 8),
                Text(
                  '${jupiterToken.id.substring(0, 4)}...${jupiterToken.id.substring(jupiterToken.id.length - 4)}',
                  style: TextStyle(
                      color: AppTheme.textGrey.withValues(alpha: 0.5),
                      fontSize: 12),
                ),
              ],
            ),
            trailing: IconButton(
              icon: Icon(
                isWatched ? Icons.check_circle : Icons.add_circle_outline,
                color: isWatched ? AppTheme.neonCyan : AppTheme.neonPurple,
              ),
              onPressed: () async {
                if (!isWatched) {
                  await Provider.of<AppStateProvider>(context, listen: false)
                      .addToWatchlistByMint(jupiterToken.id);
                } else {
                  await Provider.of<AppStateProvider>(context, listen: false)
                      .removeFromWatchlist(jupiterToken.id);
                }
              },
            ),
          ),
        );
      },
    );
  }
}
