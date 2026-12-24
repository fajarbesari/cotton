# CottonUI

Reusable Flutter component package for the **Cotton** design system — a dark, neon-accented UI kit for secure crypto notes and Web3 vault interfaces.

## Features

- Dark-mode strict palette (`#031427` deep navy + neon cyan `#00F0FF`)
- Space Grotesk typography via `google_fonts`
- Ready-to-use components:
  - `CottonButton` (primary gradient / secondary outline / text)
  - `CottonTextField` (focus glow, password toggle, icons)
  - `CottonBadge` (success / pending / encrypted / error / warning / neutral)
  - `CottonCard` (header / content / footer)
  - `CryptoAssetCard` (balance, fiat value, change %, sparkline)
  - `SecureNoteCard` (encrypted note summary)
  - `CottonTopBar` (brand logo, title, profile/actions)
  - `CottonBottomNavBar` (floating blurred nav with neon active indicator)

## Installation

Add the package to your `pubspec.yaml`:

```yaml
dependencies:
  cotton_ui:
    path: packages/cotton_ui
```

Then fetch dependencies:

```bash
flutter pub get
```

## Usage

```dart
import 'package:cotton_ui/cotton_ui.dart';
import 'package:flutter/material.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: CottonTheme.dark,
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
      appBar: const CottonTopBar(title: 'Vault'),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CottonTextField(
            label: 'Vault password',
            hintText: 'Enter password',
            prefixIcon: Icons.lock_outline_rounded,
            obscureText: true,
            enablePasswordToggle: true,
          ),
          const SizedBox(height: 16),
          CottonButton(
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
      bottomNavigationBar: CottonBottomNavBar(
        currentIndex: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          CottonNavItem(icon: Icons.home_outlined, label: 'Home'),
          CottonNavItem(icon: Icons.shield_outlined, label: 'Vault'),
          CottonNavItem(icon: Icons.settings_outlined, label: 'Settings'),
        ],
      ),
    );
  }
}
```

## Structure

```text
lib/
  cotton_ui.dart
  theme/
    app_colors.dart
    app_typography.dart
    cotton_theme.dart
  components/
    cotton_badge.dart
    cotton_bottom_nav_bar.dart
    cotton_button.dart
    cotton_card.dart
    cotton_text_field.dart
    cotton_top_bar.dart
    crypto_asset_card.dart
    secure_note_card.dart
```

See `example/lib/main.dart` for a full showcase.
