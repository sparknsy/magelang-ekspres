import 'package:flutter/material.dart';
import '../services/auth_session_service.dart';
import '../services/saved_service.dart';
import '../services/subscription_service.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'saved_screen.dart';
import 'account_screen.dart';
import 'epaper_screen.dart';
import 'article_screen.dart';
import 'premium_screen.dart';
import '../widgets/app_drawer.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int index = 0;
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();

  @override
  void initState() {
    super.initState();
    SavedService.savedIdsNotifier.addListener(_onSavedChanged);
  }

  @override
  void dispose() {
    SavedService.savedIdsNotifier.removeListener(_onSavedChanged);
    super.dispose();
  }

  void _onSavedChanged() {
    if (mounted) setState(() {});
  }

  void toggleSaved(String id) {
    if (id.isEmpty) return;
    SavedService.toggleSaved(id, userEmail: AuthSessionService.currentEmail);
  }

  void openIssue([Map<String, dynamic>? publication]) {
    if (publication == null) return;
    final publicationId = publication['id']?.toString() ?? '';
    if (publicationId.isEmpty) return;

    // Edisi gratis langsung terbuka 0 ms; edisi Premium diarahkan ke Langganan resmi jika belum VIP
    final isPremium = SubscriptionService.isEditionPremium(publication);
    if (isPremium && !SubscriptionService.isVip) {
      openPremium();
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EpaperScreen(
          publication: publication,
          isSaved: SavedService.isSaved(publicationId),
          onToggleSaved: () => toggleSaved(publicationId),
          onOpenArticle: openArticle,
        ),
      ),
    );
  }

  void openArticle(Map<String, String> article) {
    final articleId = article['id'] ?? '';
    if (articleId.isEmpty) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleScreen(
          article: article,
          isSaved: SavedService.isSaved(articleId),
          onToggleSaved: () => toggleSaved(articleId),
        ),
      ),
    );
  }

  void openPremium() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PremiumScreen(),
      ),
    );
  }

  void onSelectDrawerSection(String section) {
    if (index != 0) {
      setState(() => index = 0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _homeKey.currentState?.scrollToTarget(section);
    });
  }

  @override
  Widget build(BuildContext context) {
    final savedIds = SavedService.savedIdsNotifier.value;

    final pages = [
      HomeScreen(
        key: _homeKey,
        onOpenIssue: (publication) => openIssue(publication),
        onOpenArticle: openArticle,
        onOpenPremium: openPremium,
        onOpenSearch: () {
          setState(() => index = 1);
        },
      ),
      SearchScreen(
        onOpenArticle: openArticle,
        onOpenIssue: (publication) => openIssue(publication),
      ),
      SavedScreen(
        savedIds: savedIds,
        onOpenArticle: openArticle,
        onOpenIssue: (publication) => openIssue(publication),
        onToggleSaved: toggleSaved,
      ),
      const AccountScreen(),
    ];

    return Scaffold(
      drawer: AppDrawer(
        onSelectSection: onSelectDrawerSection,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: IndexedStack(
            index: index,
            children: pages,
          ),
        ),
      ),
      bottomNavigationBar: Container(
        color: Theme.of(context).colorScheme.surface,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (value) {
                setState(() => index = value);
              },
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: Icon(Icons.search),
                  selectedIcon: Icon(Icons.search),
                  label: 'Pencarian',
                ),
                NavigationDestination(
                  icon: Icon(Icons.bookmark_border),
                  selectedIcon: Icon(Icons.bookmark),
                  label: 'Tersimpan',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'Akun',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
