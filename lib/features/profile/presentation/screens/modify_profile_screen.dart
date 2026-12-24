import 'dart:async';

import 'package:crypnote/core/providers/text_editing_provider.dart';
import 'package:go_router/go_router.dart';

import '../../../authentication/providers/current_user_controller.dart';
import '../../../../core/static/spacing.dart';
import '../../../../core/static/text_themize.dart';
import '../../../../core/utils/extensions_build_context.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ModifyProfileScreen extends HookConsumerWidget {
  const ModifyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(currentUserControllerProvider.notifier);
    final username = ref.watch(
      textEditingControllerProvider(label: notifier.usernameId),
    );
    final firstname = ref.watch(
      textEditingControllerProvider(label: notifier.firstnameId),
    );
    final lastname = ref.watch(
      textEditingControllerProvider(label: notifier.lastnameId),
    );
    useListenable(username);
    useListenable(firstname);
    useListenable(lastname);

    final isValid =
        notifier.usernameValidator(username.text) == null &&
        notifier.usernameValidator(firstname.text) == null &&
        notifier.usernameValidator(lastname.text) == null;

    void onModify() async {
      try {
        await notifier.modifyUsername(username.text);
        await notifier.modifyName(
          firstname: firstname.text,
          lastname: lastname.text,
        );
        if (context.mounted) {
          context.showSnackBar('Profile updated');
          context.pop();
        }
      } catch (e) {
        if (context.mounted) {
          context.showSnackBar('Failed to update profile');
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Modify Profile',
          style: context.titleLarge?.copyWith(color: context.onSurface),
        ),
        actions: [
          IconButton(
            onPressed: isValid ? onModify : null,
            icon: const Icon(Icons.check),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SingleChildScrollView(
          child: Column(
            spacing: LayoutSpacing.marginVertical,
            children: [
              SizedBox(height: LayoutSpacing.spacer),
              ModifyForm(
                username: username,
                firstname: firstname,
                lastname: lastname,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ModifyForm extends HookConsumerWidget {
  const ModifyForm({
    super.key,
    required this.username,
    required this.firstname,
    required this.lastname,
  });

  final TextEditingController username;
  final TextEditingController firstname;
  final TextEditingController lastname;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(currentUserControllerProvider);
    final notifier = ref.read(currentUserControllerProvider.notifier);

    useEffect(() {
      final user = state.value;
      if (user == null) return null;
      username.text = user.login.username ?? '';
      firstname.text = user.firstname ?? '';
      lastname.text = user.lastname ?? '';
      return null;
    }, [
      state.value?.login.username,
      state.value?.firstname,
      state.value?.lastname,
    ]);

    return Column(
      spacing: ElementSpacing.vertical,
      children: [
        TextFormField(
          style: context.label?.copyWith(color: context.onSurface),
          controller: username,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            label: Text('New username'),
          ),
          validator: (value) => notifier.usernameValidator(value),
          errorBuilder: (context, errorText) => Text(errorText),
          autovalidateMode: AutovalidateMode.onUserInteraction,
        ),
        Row(
          spacing: ElementSpacing.vertical,
          children: [
            Icon(Icons.account_box, color: context.grey),
            Flexible(
              child: Text(
                'There is no exceptional innovocation to modify username unless every events in the future could be understand as the acceptable mistake',
                maxLines: 3,
                style: context.label?.copyWith(color: context.grey),
              ),
            ),
          ],
        ),
        SizedBox(height: ElementSpacing.spacer),
        TextFormField(
          controller: firstname,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            label: Text('New firstname'),
          ),
          validator: (value) => notifier.usernameValidator(value),
          errorBuilder: (context, errorText) => Text(errorText),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          style: context.label?.copyWith(color: context.onSurface),
        ),
        TextFormField(
          controller: lastname,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            label: Text('New lastname'),
          ),
          validator: (value) => notifier.usernameValidator(value),
          errorBuilder: (context, errorText) => Text(errorText),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          style: context.label?.copyWith(color: context.onSurface),
        ),
      ],
    );
  }
}
