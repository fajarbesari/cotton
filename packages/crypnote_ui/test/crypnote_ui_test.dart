import 'package:crypnote_ui/crypnote_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() {
    // Prevent runtime font fetching in widget tests.
    GoogleFonts.config.allowRuntimeFetching = false;
  });
  group('AppColors / AppTypography / Theme', () {
    test('color tokens are defined', () {
      expect(AppColors.surface, const Color(0xFF031427));
      expect(AppColors.surfaceDim, const Color(0xFF0B1C30));
      expect(AppColors.surfaceBright, const Color(0xFF2A3A4F));
      expect(AppColors.primary, const Color(0xFF00F0FF));
      expect(AppColors.accentEmerald, const Color(0xFF10B981));
      expect(AppColors.textPrimary, const Color(0xFFFFFFFF));
      expect(AppColors.textSecondary, const Color(0xFF94A3B8));
      expect(AppColors.error, const Color(0xFFEF4444));
      expect(AppColors.warning, const Color(0xFFF59E0B));
      expect(AppColors.primaryGradient.colors.length, 2);
    });

    test('typography styles have expected sizes', () {
      expect(AppTypography.headlineLarge.fontSize, 32);
      expect(AppTypography.headlineLarge.fontWeight, FontWeight.w700);
      expect(AppTypography.headlineLarge.letterSpacing, -0.5);
      expect(AppTypography.titleMedium.fontSize, 18);
      expect(AppTypography.titleMedium.fontWeight, FontWeight.w600);
      expect(AppTypography.bodyMedium.fontSize, 14);
      expect(AppTypography.bodyMedium.height, 1.5);
      expect(AppTypography.caption.fontSize, 12);
      expect(AppTypography.caption.letterSpacing, 0.5);
    });

    test('CrypnoteTheme.dark uses dark scheme and surface background', () {
      final theme = CrypnoteTheme.dark;
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, AppColors.surface);
      expect(theme.colorScheme.primary, AppColors.primary);
      expect(theme.colorScheme.error, AppColors.error);
    });
  });

  group('CrypnoteButton', () {
    testWidgets('renders primary button and handles tap', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: Center(
              child: CrypnoteButton(
                label: 'Unlock',
                onPressed: () => tapped++,
                icon: Icons.lock_open_rounded,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Unlock'), findsOneWidget);
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
      await tester.tap(find.text('Unlock'));
      await tester.pump();
      expect(tapped, 1);
    });

    testWidgets('renders secondary and text variants', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            body: Column(
              children: [
                CrypnoteButton(
                  label: 'Secondary',
                  variant: CrypnoteButtonVariant.secondary,
                  onPressed: _noop,
                ),
                CrypnoteButton(
                  label: 'Text',
                  variant: CrypnoteButtonVariant.text,
                  onPressed: _noop,
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Secondary'), findsOneWidget);
      expect(find.text('Text'), findsOneWidget);
    });

    testWidgets('shows loading indicator and blocks tap', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: CrypnoteButton(
              label: 'Loading',
              isLoading: true,
              onPressed: () => tapped++,
            ),
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Loading'), findsNothing);
      await tester.tap(find.byType(CrypnoteButton));
      await tester.pump();
      expect(tapped, 0);
    });

    testWidgets('disabled button does not fire', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: CrypnoteButton(
              label: 'Disabled',
              onPressed: null,
            ),
          ),
        ),
      );

      await tester.tap(find.text('Disabled'));
      await tester.pump();
      expect(tapped, 0);
    });
  });

  group('CrypnoteTextField', () {
    testWidgets('renders label and accepts input', (tester) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CrypnoteTextField(
                controller: controller,
                label: 'Search',
                hintText: 'Search notes...',
                prefixIcon: Icons.search_rounded,
              ),
            ),
          ),
        ),
      );

      expect(find.text('Search'), findsOneWidget);
      expect(find.text('Search notes...'), findsOneWidget);
      expect(find.byIcon(Icons.search_rounded), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'bitcoin');
      expect(controller.text, 'bitcoin');
    });

    testWidgets('password toggle switches obscurity', (tester) async {
      final controller = TextEditingController(text: 'secret');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CrypnoteTextField(
                controller: controller,
                label: 'Password',
                obscureText: true,
                enablePasswordToggle: true,
                prefixIcon: Icons.lock_outline_rounded,
              ),
            ),
          ),
        ),
      );

      // Initially obscured: visibility_off icon shown.
      expect(find.byIcon(Icons.visibility_off_rounded), findsOneWidget);
      expect(find.byIcon(Icons.visibility_rounded), findsNothing);

      await tester.tap(find.byIcon(Icons.visibility_off_rounded));
      await tester.pump();

      // Now visible.
      expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off_rounded), findsNothing);
    });
  });

  group('CrypnoteBadge', () {
    testWidgets('renders all status variants', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            body: Wrap(
              children: [
                CrypnoteBadge(
                    label: 'Success', status: CrypnoteBadgeStatus.success),
                CrypnoteBadge(
                    label: 'Pending', status: CrypnoteBadgeStatus.pending),
                CrypnoteBadge(
                    label: 'Encrypted',
                    status: CrypnoteBadgeStatus.encrypted,
                    icon: Icons.lock_rounded),
                CrypnoteBadge(
                    label: 'Error', status: CrypnoteBadgeStatus.error),
                CrypnoteBadge(
                    label: 'Warning', status: CrypnoteBadgeStatus.warning),
                CrypnoteBadge(
                    label: 'Neutral', status: CrypnoteBadgeStatus.neutral),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Success'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Encrypted'), findsOneWidget);
      expect(find.text('Error'), findsOneWidget);
      expect(find.text('Warning'), findsOneWidget);
      expect(find.text('Neutral'), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    });
  });

  group('CrypnoteCard', () {
    testWidgets('renders header, content, footer and handles tap',
        (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            body: CrypnoteCard(
              header: const Text('Header'),
              footer: const Text('Footer'),
              onTap: () => tapped++,
              child: const Text('Body'),
            ),
          ),
        ),
      );

      expect(find.text('Header'), findsOneWidget);
      expect(find.text('Body'), findsOneWidget);
      expect(find.text('Footer'), findsOneWidget);
      await tester.tap(find.text('Body'));
      await tester.pump();
      expect(tapped, 1);
    });
  });

  group('CryptoAssetCard', () {
    testWidgets('renders asset info and positive change', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: CryptoAssetCard(
                name: 'Bitcoin',
                symbol: 'BTC',
                cryptoBalance: '0.8421 BTC',
                fiatBalance: r'$52,430.20',
                changePercent: 2.45,
                trendPoints: [1, 2, 3, 4, 5, 6],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Bitcoin'), findsOneWidget);
      expect(find.text('BTC'), findsOneWidget);
      expect(find.text('0.8421 BTC'), findsOneWidget);
      expect(find.text(r'$52,430.20'), findsOneWidget);
      expect(find.text('+2.45%'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    });

    testWidgets('renders negative change', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: CryptoAssetCard(
                name: 'Ethereum',
                symbol: 'ETH',
                cryptoBalance: '12.5 ETH',
                fiatBalance: r'$38,120.00',
                changePercent: -1.18,
              ),
            ),
          ),
        ),
      );

      expect(find.text('-1.18%'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward_rounded), findsOneWidget);
    });
  });

  group('SecureNoteCard', () {
    testWidgets('renders note summary with encryption badge', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: SecureNoteCard(
                title: 'Seed phrase backup',
                snippet: 'Never share your recovery phrase.',
                dateLabel: 'Updated 2 min ago',
              ),
            ),
          ),
        ),
      );

      expect(find.text('Seed phrase backup'), findsOneWidget);
      expect(find.text('Never share your recovery phrase.'), findsOneWidget);
      expect(find.text('Updated 2 min ago'), findsOneWidget);
      expect(find.text('Encrypted'), findsOneWidget);
      // Header status icon + badge icon.
      expect(find.byIcon(Icons.lock_rounded), findsWidgets);
      expect(find.text('Decrypt'), findsOneWidget);
    });
  });

  group('CrypnoteTopBar', () {
    testWidgets('renders title and default logo/profile action',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: const Scaffold(
            appBar: CrypnoteTopBar(title: 'Vault'),
            body: SizedBox.shrink(),
          ),
        ),
      );

      expect(find.text('Vault'), findsOneWidget);
      expect(find.byType(CrypnoteLogoMark), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsOneWidget);
    });

    testWidgets('uses provided actions instead of profile button',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: Scaffold(
            appBar: CrypnoteTopBar(
              title: 'Settings',
              actions: [
                IconButton(
                  onPressed: () {},
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            body: const SizedBox.shrink(),
          ),
        ),
      );

      expect(find.text('Settings'), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
      expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
    });
  });

  group('CrypnoteBottomNavBar', () {
    testWidgets('renders items and reports taps', (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: CrypnoteTheme.dark,
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: const SizedBox.shrink(),
                bottomNavigationBar: CrypnoteBottomNavBar(
                  currentIndex: selected,
                  onTap: (index) => setState(() => selected = index),
                  items: const [
                    CrypnoteNavItem(
                        icon: Icons.home_outlined,
                        activeIcon: Icons.home_rounded,
                        label: 'Home'),
                    CrypnoteNavItem(
                        icon: Icons.account_balance_wallet_outlined,
                        label: 'Wallet'),
                    CrypnoteNavItem(
                        icon: Icons.shield_outlined, label: 'Vault'),
                    CrypnoteNavItem(
                        icon: Icons.settings_outlined, label: 'Settings'),
                  ],
                ),
              );
            },
          ),
        ),
      );

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Wallet'), findsOneWidget);
      expect(find.text('Vault'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      await tester.tap(find.text('Wallet'));
      await tester.pumpAndSettle();
      expect(selected, 1);
    });
  });
}

void _noop() {}
