# CrypnoteUI

Reusable Flutter component package for the **Crypnote** design system — a dark, neon-accented UI kit for secure crypto notes and Web3 vault interfaces.

## Features

- Dark-mode strict palette (`#031427` deep navy + neon cyan `#00F0FF`)
- Space Grotesk typography via `google_fonts`
- Ready-to-use components:
  - `CrypnoteButton` (primary gradient / secondary outline / text)
  - `CrypnoteTextField` (focus glow, password toggle, icons)
  - `CrypnoteBadge` (success / pending / encrypted / error / warning / neutral)
  - `CrypnoteCard` (header / content / footer)
  - `CryptoAssetCard` (balance, fiat value, change %, sparkline)
  - `SecureNoteCard` (encrypted note summary)
  - `CrypnoteTopBar` (brand logo, title, profile/actions)
  - `CrypnoteBottomNavBar` (floating blurred nav with neon active indicator)

## Installation

Add the package to your `pubspec.yaml`:

```yaml
dependencies:
  crypnote_ui:
    path: packages/crypnote_ui
```

Then fetch dependencies:

```bash
flutter pub get
```

## Usage

```dart
import 'package:crypnote_ui/crypnote_ui.dart';
import 'package:flutter/material.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: CrypnoteTheme.dark,
      home: const VaultScreen(),
    );
  }
}

class VaultScreen extends StatefulWidget {
  const VaultScreen({super.key});

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const CrypnoteTopBar(title: 'Vault'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CrypnoteTextField(
            label: 'Vault password',
            hintText: 'Enter password',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: true,
            enablePasswordToggle: true,
          ),
          const SizedBox(height: 16),
          CrypnoteButton(
            label: 'Unlock Vault',
            expand: true,
            onPressed: () {},
          ),
          const SizedBox(height: 16),
          const CryptoAssetCard(
            name: 'Bitcoin',
            symbol: 'BTC',
            cryptoBalance: '0.8421 BTC',
            fiatBalance: r'$52,430.20',
            changePercent: 2.45,
            trendPoints: [42000, 43100, 44000, 46000, 52430],
          ),
          const SizedBox(height: 16),
          const SecureNoteCard(
            title: 'Seed phrase backup',
            snippet: 'Never share your recovery phrase. Store it offline.',
            dateLabel: 'Updated 2 min ago',
          ),
        ],
      ),
      bottomNavigationBar: CrypnoteBottomNavBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          CrypnoteNavItem(icon: Icons.home_outlined, label: 'Home'),
          CrypnoteNavItem(icon: Icons.shield_outlined, label: 'Vault'),
          CrypnoteNavItem(icon: Icons.settings_outlined, label: 'Settings'),
        ],
      ),
    );
  }
}
```

## Structure

```text
lib/
  crypnote_ui.dart
  theme/
    app_colors.dart
    app_typography.dart
    crypnote_theme.dart
  components/
    crypnote_badge.dart
    crypnote_bottom_nav_bar.dart
    crypnote_button.dart
    crypnote_card.dart
    crypnote_text_field.dart
    crypnote_top_bar.dart
    crypto_asset_card.dart
    secure_note_card.dart
```

See `example/lib/main.dart` for a full showcase.
