import 'package:flutter/material.dart';
import '../services/auth_session_service.dart';

class AppBrandHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppBrandHeader({
    super.key,
    this.leading,
    this.showBackButton = false,
    this.onBackPressed,
    this.trailing,
    this.showBottomDivider = true,
    this.padding = const EdgeInsets.fromLTRB(14, 10, 14, 10),
  });

  final Widget? leading;
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final Widget? trailing;
  final bool showBottomDivider;
  final EdgeInsetsGeometry padding;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const navyColor = Color(0xFF102A43);

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        border: showBottomDivider
            ? Border(
                bottom: BorderSide(
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
                  width: 1,
                ),
              )
            : null,
      ),
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 520;
            return Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Optional Back Button (untuk halaman yang di-push)
                    if (showBackButton) ...[
                      IconButton(
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        iconSize: 22,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        tooltip: 'Kembali',
                        onPressed: () {
                          if (onBackPressed != null) {
                            onBackPressed!();
                          } else {
                            Navigator.of(context).maybePop();
                          }
                        },
                      ),
                      const SizedBox(width: 6),
                    ] else if (leading != null) ...[
                      leading!,
                      const SizedBox(width: 8),
                    ],

                    // Logo Magelang Ekspres
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/images/logo-aplikasi.png',
                          width: 42,
                          height: 42,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: navyColor,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            alignment: Alignment.center,
                            child: const Text(
                              'ME',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Identitas: Tulisan MAGELANG EKSPRES & Slogan Resmi
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'MAGELANG EKSPRES',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : const Color(0xFF0C2542),
                              letterSpacing: -0.4,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Akurat, Terpercaya, dan Menginspirasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.8,
                              fontStyle: FontStyle.italic,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFDC2626),
                              letterSpacing: 0.1,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (!isWide) ...[
                      const SizedBox(width: 6),
                      _buildCenterGreetingPill(isDark, compact: true),
                    ] else
                      const Spacer(),

                    if (trailing != null) ...[
                      const SizedBox(width: 8),
                      trailing!,
                    ],
                  ],
                ),
                // Pada layar lebar, tampilkan teks "Selamat Datang, Tamu 👋" tepat di tengah (center)
                if (isWide)
                  IgnorePointer(
                    child: _buildCenterGreetingPill(isDark, compact: false),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildCenterGreetingPill(bool isDark, {required bool compact}) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthSessionService.currentUserNotifier,
      builder: (context, user, _) {
        final rawName = user?['full_name']?.toString().trim() ?? '';
        final email = user?['email']?.toString().trim() ?? '';
        final displayName = rawName.isNotEmpty
            ? rawName.split(' ').first
            : (email.contains('@') ? email.split('@').first : 'Tamu');
        final text = user != null ? 'Selamat Datang, $displayName 👋' : 'Selamat Datang, Tamu 👋';

        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 14, vertical: compact ? 4 : 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF0F9FF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFBAE6FD),
            ),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 10 : 12.5,
              fontWeight: FontWeight.w800,
              color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0C2542),
            ),
          ),
        );
      },
    );
  }
}
