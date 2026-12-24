import 'package:crypnote_ui/crypnote_ui.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const CrypnoteExampleApp());
}

/// Demo app showcasing CrypnoteUI with live Light/Dark theme switching.
class CrypnoteExampleApp extends StatefulWidget {
  const CrypnoteExampleApp({super.key});

  @override
  State<CrypnoteExampleApp> createState() => _CrypnoteExampleAppState();
}

class _CrypnoteExampleAppState extends State<CrypnoteExampleApp> {
  ThemeMode _mode = ThemeMode.light;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CrypnoteUI Demo',
      debugShowCheckedModeBanner: false,
      theme: CrypnoteTheme.light,
      darkTheme: CrypnoteTheme.dark,
      themeMode: _mode,
      home: CrypnoteShowcaseScreen(
        isDark: _mode == ThemeMode.dark,
        onToggleTheme: () {
          setState(() {
            _mode = _mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
          });
        },
      ),
    );
  }
}

/// Interactive showcase screen.
class CrypnoteShowcaseScreen extends StatefulWidget {
  const CrypnoteShowcaseScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  final bool isDark;
  final VoidCallback onToggleTheme;

  @override
  State<CrypnoteShowcaseScreen> createState() => _CrypnoteShowcaseScreenState();
}

class _CrypnoteShowcaseScreenState extends State<CrypnoteShowcaseScreen> {
  int _navIndex = 0;
  bool _biometric = true;
  bool _autoLock = true;
  double _lockMinutes = 5;
  bool _noteLocked = true;
  final _searchController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _decryptNote() async {
    final result = await showCrypnoteModalBottomSheet<String>(
      context: context,
      builder: (context) => CrypnotePinSheet(
        onBiometric: () {
          CrypnoteInteractiveToast.show(
            context,
            title: 'Biometric',
            message: 'Biometric verification requested.',
            type: CrypnoteToastType.info,
          );
        },
      ),
    );

    if (!mounted || result == null) return;
    setState(() => _noteLocked = false);
    CrypnoteInteractiveToast.show(
      context,
      title: 'Decrypted',
      message: 'Note decrypted successfully.',
      type: CrypnoteToastType.success,
    );
  }

  void _copyCiphertext() {
    CrypnoteInteractiveToast.show(
      context,
      title: 'Copied',
      message: 'Ciphertext copied to clipboard.',
      type: CrypnoteToastType.info,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = CrypnotePalette.of(context);
    return Scaffold(
      backgroundColor: p.surface,
      appBar: CrypnoteTopBar(
        title: 'Crypnote Vault',
        actions: [
          IconButton(
            onPressed: widget.onToggleTheme,
            tooltip:
                widget.isDark ? 'Switch to light mode' : 'Switch to dark mode',
            icon: Icon(
              widget.isDark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
              color: AppColors.primary,
            ),
          ),
          IconButton(
            onPressed: () => CrypnoteInteractiveToast.show(
              context,
              title: 'Settings',
              message: 'Settings panel is not wired in this demo.',
              type: CrypnoteToastType.warning,
            ),
            icon: Icon(Icons.settings_outlined, color: p.textPrimary),
          ),
        ],
      ),
      floatingActionButton: CrypnoteFloatingActionButton(
        tooltip: 'New encrypted note',
        onPressed: () => CrypnoteInteractiveToast.show(
          context,
          title: 'New note',
          message: 'Encrypted note composer opened.',
          type: CrypnoteToastType.success,
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
          children: [
            Text(
              'Secure your crypto notes',
              style: CrypnoteTypography.headlineLarge
                  .copyWith(color: p.textPrimary),
            ),
            const SizedBox(height: 8),
            Text(
              'Light/dark adaptive vault UI with floating, interactive components.',
              style: CrypnoteTypography.bodyMedium
                  .copyWith(color: p.textSecondary),
            ),
            const SizedBox(height: 20),
            const VaultStatusBanner(),
            const SizedBox(height: 20),
            CrypnoteTextField(
              controller: _searchController,
              label: 'Search',
              hintText: 'Search notes or assets...',
              prefixIcon: Icons.search_rounded,
            ),
            const SizedBox(height: 14),
            CrypnoteTextField(
              controller: _passwordController,
              label: 'Vault password',
              hintText: 'Enter your password',
              prefixIcon: Icons.lock_outline_rounded,
              obscureText: true,
              enablePasswordToggle: true,
            ),
            const SizedBox(height: 20),
            CrypnoteCard(
              glow: true,
              header: Text(
                'Security controls',
                style: CrypnoteTypography.titleMedium
                    .copyWith(color: p.textPrimary),
              ),
              child: Column(
                children: [
                  CrypnoteToggle(
                    value: _biometric,
                    onChanged: (v) => setState(() => _biometric = v),
                    label: 'Biometric Unlock',
                    description: 'Use fingerprint or face to unlock vault.',
                  ),
                  const SizedBox(height: 14),
                  CrypnoteToggle(
                    value: _autoLock,
                    onChanged: (v) => setState(() => _autoLock = v),
                    label: 'Auto-Lock',
                    description: 'Lock vault automatically when inactive.',
                  ),
                  const SizedBox(height: 8),
                  CrypnoteSlider(
                    value: _lockMinutes,
                    min: 1,
                    max: 30,
                    divisions: 29,
                    label: 'Auto-Lock Timer',
                    valueLabel: '${_lockMinutes.round()} min',
                    onChanged: _autoLock
                        ? (v) => setState(() => _lockMinutes = v)
                        : null,
                    enabled: _autoLock,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Crypto assets',
                style: CrypnoteTypography.titleMedium
                    .copyWith(color: p.textPrimary)),
            const SizedBox(height: 12),
            CryptoAssetCard(
              name: 'Bitcoin',
              symbol: 'BTC',
              cryptoBalance: '0.8421 BTC',
              fiatBalance: r'$52,430.20',
              changePercent: 2.45,
              trendPoints: const [
                42000,
                42500,
                42300,
                43100,
                42800,
                44000,
                45200,
                44800,
                46000,
                47000,
                46800,
                52430
              ],
              onTap: () => CrypnoteInteractiveToast.show(context,
                  message: 'Bitcoin asset opened.',
                  type: CrypnoteToastType.info),
            ),
            const SizedBox(height: 12),
            const CryptoAssetCard(
              name: 'Ethereum',
              symbol: 'ETH',
              cryptoBalance: '12.50 ETH',
              fiatBalance: r'$38,120.00',
              changePercent: -1.18,
              trendPoints: [
                3200,
                3180,
                3220,
                3150,
                3100,
                3050,
                3080,
                3000,
                2980,
                3040,
                3010,
                2960
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                    child: Text('Secure notes',
                        style: CrypnoteTypography.titleMedium
                            .copyWith(color: p.textPrimary))),
                CrypnoteBadge(
                  label: _noteLocked ? 'Locked' : 'Unlocked',
                  status: _noteLocked
                      ? CrypnoteBadgeStatus.locked
                      : CrypnoteBadgeStatus.unlocked,
                  icon: _noteLocked
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                ),
              ],
            ),
            const SizedBox(height: 12),
            SecureNoteCard(
              title: 'Seed phrase backup',
              snippet: _noteLocked
                  ? 'U2FsdGVkX1+8mK3pQ9vL2nR7... 0xA4F1-ENCRYPTED'
                  : 'Never share your recovery phrase. Store it offline and verify word order.',
              dateLabel: 'Updated 2 min ago',
              isLocked: _noteLocked,
              onAction: _noteLocked ? _decryptNote : _copyCiphertext,
              actionLabel: _noteLocked ? 'Decrypt' : 'Copy',
            ),
            const SizedBox(height: 12),
            const SecureNoteCard(
              title: 'Exchange API keys',
              snippet: 'U2FsdGVkX19xPz7kLm2Q... ciphertext payload',
              dateLabel: 'Updated Dec 24, 2026',
              isLocked: true,
              encryptionLabel: 'AES-256',
            ),
            const SizedBox(height: 20),
            CrypnoteButton(
              label: 'Show interactive toast',
              variant: CrypnoteButtonVariant.secondary,
              expand: true,
              icon: Icons.notifications_active_outlined,
              onPressed: () => CrypnoteInteractiveToast.show(
                context,
                title: 'Vault synced',
                message: 'Encrypted notes are up to date.',
                type: CrypnoteToastType.success,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: CrypnoteFloatingBottomNavBar(
        currentIndex: _navIndex,
        onTap: (index) => setState(() => _navIndex = index),
        items: const [
          CrypnoteNavItem(
              icon: Icons.home_outlined,
              activeIcon: Icons.home_rounded,
              label: 'Home'),
          CrypnoteNavItem(
              icon: Icons.account_balance_wallet_outlined,
              activeIcon: Icons.account_balance_wallet_rounded,
              label: 'Wallet'),
          CrypnoteNavItem(
              icon: Icons.shield_outlined,
              activeIcon: Icons.shield_rounded,
              label: 'Vault'),
          CrypnoteNavItem(
              icon: Icons.settings_outlined,
              activeIcon: Icons.settings_rounded,
              label: 'Settings'),
        ],
      ),
    );
  }
}
