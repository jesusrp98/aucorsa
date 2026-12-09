import 'dart:convert';

import 'package:aucorsa/bonobus/cubits/aucorsa_movements_cubit.dart';
import 'package:aucorsa/bonobus/cubits/bonobus_cubit.dart';
import 'package:aucorsa/bonobus/cubits/bonobus_sync_cubit.dart';
import 'package:aucorsa/bonobus/models/aucorsa_card.dart';
import 'package:aucorsa/common/utils/app_group_bridge.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

const _journey = AucorsaCardMovement(
  date: '08-12-2026',
  time: '09:15',
  operation: 'Validación',
  amount: '0,80 €',
);

const _topUp = AucorsaCardMovement(
  date: '07-12-2026',
  time: '18:02',
  operation: 'Recarga online',
  amount: '10,00 €',
  activation: AucorsaRechargeActivation.pending,
);

void main() {
  late _MemoryStorage storage;
  late List<String?> payloads;

  Future<AppGroupSyncOutcome> record(String? payload) async {
    payloads.add(payload);
    return AppGroupSyncOutcome.synced;
  }

  Map<String, dynamic> decoded(String? payload) =>
      jsonDecode(payload!) as Map<String, dynamic>;

  setUp(() {
    storage = _MemoryStorage();
    HydratedBloc.storage = storage;
    payloads = [];
  });

  test('sends nothing for the watch while there is no bonobus', () async {
    final bonobus = BonobusCubit();
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();

    expect(payloads, [null]);
  });

  test('sends the card with the history stored for it', () async {
    await storage.write(AucorsaMovementsCubit.storageKey('0546174400'), {
      'movements': [_journey.toJson(), _topUp.toJson()],
      'nextPage': 2,
      'hasReachedMax': false,
    });
    final bonobus = BonobusCubit()
      ..selectProvider(BonobusProvider.aucorsa, id: '0546174400')
      ..scanned(balance: '8,87 €');
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();

    final payload = decoded(payloads.last);
    expect(payload['provider'], 'aucorsa');
    expect(payload['id'], '0546174400');
    expect(payload['balance'], '8,87 €');
    expect(payload['lastUpdated'], isA<int>());
    expect(payload['movements'], [
      {
        'date': '08-12-2026',
        'time': '09:15',
        'operation': 'Validación',
        'amount': '0,80 €',
        'activation': null,
      },
      {
        'date': '07-12-2026',
        'time': '18:02',
        'operation': 'Recarga online',
        'amount': '10,00 €',
        'activation': 'pending',
      },
    ]);
  });

  test('leaves the history out until the phone downloaded one', () async {
    final bonobus = BonobusCubit()
      ..selectProvider(BonobusProvider.aucorsa, id: '0546174400');
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();

    expect(decoded(payloads.last)['movements'], isNull);
  });

  test('passes on the history the movements page shows', () async {
    final bonobus = BonobusCubit()
      ..selectProvider(BonobusProvider.aucorsa, id: '0546174400');
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();

    sync.updateMovements('0546174400', const [_journey]);
    await pumpEventQueue();

    expect(decoded(payloads.last)['movements'], hasLength(1));

    // History for a card the user since replaced is not this card's history.
    bonobus.selectProvider(BonobusProvider.aucorsa, id: '1234567890');
    await pumpEventQueue();
    expect(decoded(payloads.last)['id'], '1234567890');
    expect(decoded(payloads.last)['movements'], isNull);
  });

  test('does not resend a payload the watch already has', () async {
    final bonobus = BonobusCubit()
      ..selectProvider(BonobusProvider.aucorsa, id: '0546174400');
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();
    final sent = payloads.length;

    // Only the error changes, which the watch never sees.
    bonobus.clearError();
    await sync.syncNow();

    expect(payloads, hasLength(sent));
  });

  test('tells the watch once the bonobus is removed', () async {
    final bonobus = BonobusCubit()
      ..selectProvider(BonobusProvider.consorcio, id: '12345')
      ..scanned(balance: '3,00 €');
    final sync = BonobusSyncCubit(bonobus: bonobus, sync: record);
    addTearDown(() async {
      await sync.close();
      await bonobus.close();
    });
    await pumpEventQueue();
    expect(decoded(payloads.last)['provider'], 'consorcio');
    expect(decoded(payloads.last)['movements'], isNull);

    await bonobus.delete();
    await pumpEventQueue();

    expect(payloads.last, isNull);
  });
}

class _MemoryStorage implements Storage {
  final Map<String, dynamic> _store = {};

  @override
  dynamic read(String key) => _store[key];

  @override
  Future<void> write(String key, dynamic value) async => _store[key] = value;

  @override
  Future<void> delete(String key) async => _store.remove(key);

  @override
  Future<void> clear() async => _store.clear();

  @override
  Future<void> close() async {}
}
