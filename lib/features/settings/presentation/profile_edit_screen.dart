import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/user_profile.dart';
import '../domain/profile_providers.dart';
import '../domain/settings_edit_state.dart';
import 'widgets/shared_form_widgets.dart';

/// StateNotifierProvider local (autoDispose) de la edición del perfil. Se
/// arranca con un estado "vacío" y se puebla (vía `ref.listen`) cuando el
/// provider de perfil termina de cargar; al salir de la pantalla se descarta
/// (evita stale de sesiones anteriores).
final profileEditProvider =
    StateNotifierProvider.autoDispose<ProfileEditNotifier, ProfileEditState>(
        (ref) {
  final notifier = ProfileEditNotifier(const ProfileEditState(
    fullName: '',
    sex: Sex.male,
    birthDate: null,
  ));
  // Perfil ya en memoria → `ref.listen` no se dispara: sembrar aquí.
  final profile = ref.read(userProfileProvider).valueOrNull;
  if (profile != null) {
    notifier.load(
      fullName: profile.fullName ?? '',
      sex: profile.sex,
      birthDate: profile.birthDate,
    );
  }
  return notifier;
});

class ProfileEditScreen extends ConsumerWidget {
  const ProfileEditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(userProfileProvider);

    // Repoblar cuando el perfil termina de cargar (o recarga por alguna
    // invalidación externa), mientras el usuario NO esté editando (dirty).
    ref.listen(userProfileProvider, (prev, next) {
      final profile = next.valueOrNull;
      if (profile == null) return;
      if (ref.read(profileEditProvider).dirty) return;
      ref.read(profileEditProvider.notifier).load(
            fullName: profile.fullName ?? '',
            sex: profile.sex,
            birthDate: profile.birthDate,
          );
    });

    final state = ref.watch(profileEditProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('No se pudo cargar el perfil')),
        data: (profile) {
          if (profile == null) {
            return const Center(child: Text('Perfil no encontrado'));
          }
          return _ProfileForm(state: state);
        },
      ),
    );
  }
}

class _ProfileForm extends ConsumerWidget {
  const _ProfileForm({required this.state});

  final ProfileEditState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(profileEditProvider.notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nombre',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: state.fullName,
            onChanged: notifier.setFullName,
            decoration: const InputDecoration(hintText: 'Tu nombre'),
          ),
          const SizedBox(height: 32),
          SexBirthDateField(
            sex: state.sex,
            birthDate: state.birthDate,
            onSexChanged: notifier.setSex,
            onBirthDateChanged: notifier.setBirthDate,
          ),
          const SizedBox(height: 40),
          _SaveProfileButton(state: state),
        ],
      ),
    );
  }
}

class _SaveProfileButton extends ConsumerStatefulWidget {
  const _SaveProfileButton({required this.state});

  final ProfileEditState state;

  @override
  ConsumerState<_SaveProfileButton> createState() => _SaveProfileButtonState();
}

class _SaveProfileButtonState extends ConsumerState<_SaveProfileButton> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final canSave = widget.state.canSave && !_saving;

    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: canSave ? _save : null,
        child: _saving
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Text('Guardar'),
      ),
    );
  }

  Future<void> _save() async {
    final state = widget.state;
    setState(() => _saving = true);
    try {
      await ref.read(profileRepositoryProvider).update(
            fullName: state.fullName,
            sex: state.sex,
            birthDate: state.birthDate,
          );
      ref.invalidate(userProfileProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Perfil actualizado')),
      );
      context.pop();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
