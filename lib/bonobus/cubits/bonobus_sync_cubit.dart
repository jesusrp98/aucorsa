import 'dart:async';
import 'dart:convert';

import 'package:aucorsa/bonobus/cubits/aucorsa_movements_cubit.dart';
import 'package:aucorsa/bonobus/cubits/bonobus_cubit.dart';
import 'package:aucorsa/bonobus/models/aucorsa_card.dart';
import 'package:aucorsa/common/utils/app_group_bridge.dart';
import 'package:hydrated_bloc/hydrated_bloc.dart';

/// Reads the movement history cached for [cardNumber], or `null` when it was
/// never downloaded.
typedef StoredMovementsReader = List<AucorsaCardMovement>? Function(
  String cardNumber,
);

/// Mirrors the bonobus to the Apple Watch, along with the last movement history
/// this phone downloaded for it.
///
/// Only history the movements page already cached is sent. The AUCORSA session
/// that downloads it is a credential, and it never leaves the phone.
///
/// Must be provided with `lazy: false`: nothing in the UI reads this cubit, so
/// a lazy provider would never construct it and the watch would never hear
/// about the bonobus.
class BonobusSyncCubit extends Cubit<AppGroupSyncOutcome?> {
  static const payloadVersion = 1;

  final BonobusCubit _bonobus;
  final BonobusSyncCallback _sync;
  final StoredMovementsReader _readMovements;

  late final StreamSubscription<BonobusState> _subscription;

  /// The history the movements page last showed, which may be newer than what
  /// storage holds while its write is still in flight.
  ({String cardNumber, List<AucorsaCardMovement> movements})? _shown;

  /// The payload the watch already has, so loading states and identical
  /// refreshes do not wake it up again.
  String? _lastPayload;
  bool _hasSynced = false;
  bool _isSyncing = false;
  bool _isResyncQueued = false;

  new({
    required BonobusCubit bonobus,
    BonobusSyncCallback? sync,
    StoredMovementsReader? readMovements,
  }) : _bonobus = bonobus,
       _sync = sync ?? AppGroupBridge.syncBonobus,
       _readMovements = readMovements ?? storedMovements,
       super(null) {
    // `stream` does not replay the current value, so this seeds the watch.
    unawaited(syncNow());

    _subscription = bonobus.stream.listen((_) => unawaited(syncNow()));
  }

  /// The movement history [AucorsaMovementsCubit] persisted for [cardNumber].
  static List<AucorsaCardMovement>? storedMovements(String cardNumber) {
    final stored = HydratedBloc.storage.read(
      AucorsaMovementsCubit.storageKey(cardNumber),
    );
    if (stored is! Map) return null;

    return AucorsaMovementsState.fromJson(Map<String, dynamic>.from(stored))
        .movements;
  }

  /// Sends the history the movements page is showing for [cardNumber].
  void updateMovements(String cardNumber, List<AucorsaCardMovement> movements) {
    _shown = (cardNumber: cardNumber, movements: movements);
    unawaited(syncNow());
  }

  /// Pushes the current bonobus to the watch, unless it already has it.
  Future<void> syncNow() async {
    if (isClosed) return;

    if (_isSyncing) {
      _isResyncQueued = true;
      return;
    }

    final payload = _payload();
    if (_hasSynced && payload == _lastPayload) return;

    _isSyncing = true;
    final outcome = await _sync(payload);
    _isSyncing = false;

    if (outcome == AppGroupSyncOutcome.synced) {
      _lastPayload = payload;
      _hasSynced = true;
    }
    if (!isClosed) emit(outcome);

    if (_isResyncQueued && !isClosed) {
      _isResyncQueued = false;
      return await syncNow();
    }
  }

  String? _payload() {
    final state = _bonobus.state;
    final provider = state.provider;
    final cardNumber = state.id;
    if (provider == null || cardNumber == null) return null;

    final shown = _shown;
    final movements = provider != BonobusProvider.aucorsa
        ? null
        : shown != null && shown.cardNumber == cardNumber
        ? shown.movements
        : _readMovements(cardNumber);

    return jsonEncode({
      'version': payloadVersion,
      'provider': provider.name,
      'id': cardNumber,
      'name': state.name,
      'balance': state.balance,
      'lastUpdated': state.lastUpdated?.millisecondsSinceEpoch,
      'movements': movements == null
          ? null
          : [
              for (final movement in movements)
                {
                  'date': movement.date,
                  'time': movement.time,
                  'operation': movement.operation,
                  'amount': movement.amount,
                  'activation': movement.activation?.name,
                },
            ],
    });
  }

  @override
  Future<void> close() async {
    _isResyncQueued = false;
    await _subscription.cancel();

    return await super.close();
  }
}
