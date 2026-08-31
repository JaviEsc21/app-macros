import 'package:app_macros/core/models/burn_entry.dart';
import 'package:app_macros/features/diary/domain/burn_providers.dart';
import 'package:app_macros/features/diary/domain/diary_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_burn_repository.dart';

/// Providers de calorías gastadas del día (decisión D8).
/// El repo real se sustituye por [FakeBurnRepository] vía override.
void main() {
  late FakeBurnRepository repo;
  late ProviderContainer container;

  setUp(() {
    repo = FakeBurnRepository();
    container = ProviderContainer(
      overrides: [
        burnLogRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });

  tearDown(() => container.dispose());

  test('dailyBurnProvider carga el registro de la fecha seleccionada', () async {
    final date = DateTime(2026, 8, 30);
    final burn = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: date,
      caloriesKcal: 400,
      source: 'manual',
    );
    repo.burnsByDate[date] = burn;

    container.read(selectedDateProvider.notifier).state = date;
    final result = await container.read(dailyBurnProvider.future);

    expect(result, isNotNull);
    expect(result!.caloriesKcal, 400);
    // El repo consultó exactamente la fecha seleccionada.
    expect(repo.requestedDates, [date]);
  });

  test('cambiar la fecha recarga el provider con la nueva', () async {
    final first = DateTime(2026, 8, 30);
    final second = DateTime(2026, 8, 31);
    repo.burnsByDate[first] = BurnEntry(
      id: 'b-1',
      userId: 'user-123',
      loggedDate: first,
      caloriesKcal: 400,
      source: 'manual',
    );
    repo.burnsByDate[second] = BurnEntry(
      id: 'b-2',
      userId: 'user-123',
      loggedDate: second,
      caloriesKcal: 900,
      source: 'manual',
    );

    container.read(selectedDateProvider.notifier).state = first;
    final firstBurn = await container.read(dailyBurnProvider.future);
    expect(firstBurn!.caloriesKcal, 400);

    container.read(selectedDateProvider.notifier).state = second;
    final secondBurn = await container.read(dailyBurnProvider.future);

    expect(secondBurn!.caloriesKcal, 900);
    expect(repo.requestedDates, [first, second]);
  });

  test('devuelve null cuando no hay registro para la fecha', () async {
    final date = DateTime(2026, 8, 30);
    container.read(selectedDateProvider.notifier).state = date;

    final result = await container.read(dailyBurnProvider.future);

    expect(result, isNull);
    expect(repo.requestedDates, [date]);
  });

  test('invalidate recarga el provider tras un upsert', () async {
    final date = DateTime(2026, 8, 30);
    container.read(selectedDateProvider.notifier).state = date;
    expect(await container.read(dailyBurnProvider.future), isNull);

    await repo.upsertManual(caloriesKcal: 450, date: date);
    container.invalidate(dailyBurnProvider);

    final result = await container.read(dailyBurnProvider.future);
    expect(result!.caloriesKcal, 450);
  });
}
