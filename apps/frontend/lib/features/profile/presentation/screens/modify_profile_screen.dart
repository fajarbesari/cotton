import 'dart:async';
import 'package:cotton/core/providers/text_editing_provider.dart';
import 'package:cotton/core/utils/email.dart';
import 'package:cotton/core/utils/responsive.dart';
import 'package:cotton/l10n/app_localization.dart';
import 'package:cotton/widgets/page_body_container.dart';
import 'package:cotton_ui/cotton_ui.dart';
import 'package:go_router/go_router.dart';
import '../../../authentication/providers/current_user_controller.dart';
import '../../../../core/utils/extensions_build_context.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class ModifyProfileScreen extends HookConsumerWidget {
  const ModifyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(currentUserControllerProvider.notifier);
    final username =
        ref.watch(textEditingControllerProvider(label: notifier.usernameId));
    final firstname =
        ref.watch(textEditingControllerProvider(label: notifier.firstnameId));
    final lastname =
        ref.watch(textEditingControllerProvider(label: notifier.lastnameId));
    useListenable(username);
    useListenable(firstname);
    useListenable(lastname);

    String? nameValidator(String? value) {
      final v = (value ?? '').trim();
      if (v.isEmpty) return null;
      // Any alphabet, and the digits and dots that an email can bring into the
      // name an account starts with.
      final ok = RegExp(r"^[\p{L}\p{M}\p{N}\s.'’_+-]+$", unicode: true)
          .hasMatch(v);
      return ok
          ? null
          : (l10n?.nameValidation ?? "Name can't contain special characters.");
    }

    final saving = useState(false);
    final currentUsername =
        ref.watch(currentUserControllerProvider).value?.login.username;
    final isUsernameValid = username.text == currentUsername ||
        notifier.usernameValidator(username.text) == null;
    final isValid = isUsernameValid &&
        nameValidator(firstname.text) == null &&
        nameValidator(lastname.text) == null;

    Future<void> onModify() async {
      saving.value = true;
      try {
        if (username.text != currentUsername) {
          await notifier.modifyUsername(username.text);
        }
        await notifier.modifyName(
            firstname: firstname.text.trim(), lastname: lastname.text.trim());
        if (context.mounted) {
          context.showSnackBar(l10n?.profileUpdated ?? 'Profile updated.');
          context.pop();
        }
      } catch (_) {
        if (context.mounted) {
          context.showSnackBar(
              l10n?.profileUpdateFailed ?? "Couldn't update profile. Try again.");
        }
      } finally {
        if (context.mounted) saving.value = false;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n?.editProfile ?? 'Edit profile')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: PageBodyContainer(
            maxWidth: CottonLayout.maxFormWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                _ModifyForm(
                    username: username,
                    firstname: firstname,
                    lastname: lastname,
                    nameValidator: nameValidator),
                const SizedBox(height: 24),
                CottonButton(
                  label: l10n?.saveChanges ?? 'Save changes',
                  icon: Icons.check_rounded,
                  expand: true,
                  isLoading: saving.value,
                  onPressed: isValid
                      ? () {
                          unawaited(onModify());
                        }
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ModifyForm extends HookConsumerWidget {
  const _ModifyForm(
      {required this.username,
      required this.firstname,
      required this.lastname,
      required this.nameValidator});
  final TextEditingController username;
  final TextEditingController firstname;
  final TextEditingController lastname;
  final String? Function(String?) nameValidator;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(currentUserControllerProvider);
    final notifier = ref.read(currentUserControllerProvider.notifier);

    final didPrefill = useRef(false);
    final user = state.value;
    useEffect(() {
      if (didPrefill.value) return null;
      final u = user;
      if (u == null) return null;
      // Defer to after frame so TextFields are mounted.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (didPrefill.value) return;
        username.text = u.login.username;
        firstname.text = u.firstname ?? '';
        lastname.text = u.lastname ?? '';
        didPrefill.value = true;
      });
      return null;
    }, [user?.login.username, user?.firstname, user?.lastname, user != null]);

    // The backend knows the account by this email. Changing it here alone would
    // lock the user out of sign-in and sync.
    final isEmail = normalizeEmail(user?.login.username ?? '') != null;

    return Column(
      children: [
        CottonTextField(
          controller: username,
          label: l10n?.username ?? 'Username',
          hintText: l10n?.username ?? 'Username',
          helperText: isEmail
              ? (l10n?.signInEmailHelper ??
                  "You sign in with this email. It can't be changed here.")
              : (l10n?.usernameHelper ?? "Use a name you'll recognize."),
          readOnly: isEmail,
          prefixIcon: Icons.person_outline_rounded,
          textInputAction: TextInputAction.next,
          validator: (value) => notifier.usernameValidator(value),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide =
                constraints.maxWidth >= CottonBreakpoints.compact;
            final first = CottonTextField(
              controller: firstname,
              label: l10n?.firstNameLabel ?? 'First name',
              hintText: l10n?.optional ?? 'Optional',
              textInputAction: TextInputAction.next,
              validator: nameValidator,
              autovalidateMode: AutovalidateMode.onUserInteraction,
            );
            final last = CottonTextField(
              controller: lastname,
              label: l10n?.lastNameLabel ?? 'Last name',
              hintText: l10n?.optional ?? 'Optional',
              textInputAction: TextInputAction.done,
              validator: nameValidator,
              autovalidateMode: AutovalidateMode.onUserInteraction,
            );
            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: first),
                  const SizedBox(width: 12),
                  Expanded(child: last),
                ],
              );
            }
            return Column(
              children: [
                first,
                const SizedBox(height: 16),
                last,
              ],
            );
          },
        ),
      ],
    );
  }
}
