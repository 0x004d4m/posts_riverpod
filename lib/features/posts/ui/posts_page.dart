import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../notifier/posts_notifier.dart';
import '../notifier/posts_state.dart';
import '../../../core/utils/debouncer.dart';
import '../../auth/notifier/auth_notifier.dart';
import 'widgets/post_card.dart';
import 'widgets/loading_view.dart';
import 'widgets/error_view.dart';
import 'widgets/empty_view.dart';

/// Main posts page
/// Displays search bar, posts list, and load more button
class PostsPage extends ConsumerStatefulWidget {
  const PostsPage({super.key});
  
  @override
  ConsumerState<PostsPage> createState() => _PostsPageState();
}

class _PostsPageState extends ConsumerState<PostsPage> {
  final TextEditingController _searchController = TextEditingController();
  final Debouncer _debouncer = Debouncer(delay: const Duration(milliseconds: 500));
  
  @override
  void initState() {
    super.initState();
    // Load initial posts
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(postsNotifierProvider.notifier).load();
    });
  }
  
  @override
  void dispose() {
    _searchController.dispose();
    _debouncer.dispose();
    super.dispose();
  }
  
  void _onSearchChanged(String query) {
    // Debounce search to avoid too many API calls
    _debouncer.call(() {
      ref.read(postsNotifierProvider.notifier).search(query);
    });
  }
  
  void _onLoadMore() {
    ref.read(postsNotifierProvider.notifier).loadMore().catchError((error) {
      // Show snackbar for load more errors (non-blocking)
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load more posts: ${error.toString()}'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => ref.read(postsNotifierProvider.notifier).loadMore(),
            ),
          ),
        );
      }
    });
  }
  
  void _handleLogout() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(authNotifierProvider.notifier).logout();
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
  
  Widget _buildPostsContent(PostsState state) {
    if (state is PostsLoading) {
      return const LoadingView();
    }
    
    if (state is PostsError) {
      return ErrorView(
        message: state.message,
        onRetry: () => ref.read(postsNotifierProvider.notifier).retry(),
      );
    }
    
    if (state is PostsEmpty) {
      return EmptyView(searchQuery: state.searchQuery);
    }
    
    if (state is PostsSuccess) {
      if (state.posts.isEmpty) {
        return EmptyView(searchQuery: state.currentSearchQuery);
      }
      
      return Column(
        children: [
          // Posts list
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                if (state.currentSearchQuery != null) {
                  await ref.read(postsNotifierProvider.notifier).search(state.currentSearchQuery!);
                } else {
                  await ref.read(postsNotifierProvider.notifier).load();
                }
              },
              child: ListView.builder(
                itemCount: state.posts.length,
                itemBuilder: (context, index) {
                  return PostCard(post: state.posts[index]);
                },
              ),
            ),
          ),
          // Load more button
          if (state.hasMore)
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: state.isLoadingMore ? null : _onLoadMore,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: state.isLoadingMore
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Text('Load More'),
                ),
              ),
            ),
        ],
      );
    }
    
    // Initial state
    return const LoadingView();
  }
  
  @override
  Widget build(BuildContext context) {
    final postsState = ref.watch(postsNotifierProvider);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Posts'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _handleLogout,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: Column(
        children: [
          // Search bar
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search posts...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _searchController,
                  builder: (context, value, child) {
                    return value.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(postsNotifierProvider.notifier).load();
                            },
                          )
                        : const SizedBox.shrink();
                  },
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
              onChanged: _onSearchChanged,
            ),
          ),
          // Posts list
          Expanded(
            child: _buildPostsContent(postsState),
          ),
        ],
      ),
    );
  }
}

