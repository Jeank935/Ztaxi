import 'dart:async';

import 'package:flutter/material.dart';

import '../trips/trip.dart';
import '../trips/trip_format.dart';
import '../trips/trip_panel.dart';
import '../ui/ztaxi_theme.dart';
import '../ui/ztaxi_widgets.dart';
import 'nearby_requests.dart';

/// Not connected: explains what going online shares.
class OfflinePanel extends StatelessWidget {
  const OfflinePanel({
    super.key,
    required this.starting,
    required this.onConnect,
  });

  final bool starting;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeading(
        'Estás desconectado',
        detail: 'Conéctate para recibir pedidos de pasajeros cerca de ti.',
      ),
      const SizedBox(height: 14),
      const _Privacy(
        text:
            'Mientras estés conectado, los pasajeros ven tu taxi en el mapa '
            'en un lugar aproximado. Tu ubicación exacta solo la ve el '
            'pasajero de tu viaje.',
      ),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: starting ? null : onConnect,
        style: FilledButton.styleFrom(
          backgroundColor: ZColors.go,
          foregroundColor: const Color(0xff04210f),
          minimumSize: const Size(48, 60),
        ),
        icon:
            starting
                ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
                : const Icon(Icons.power_settings_new_rounded),
        label: Text(starting ? 'Revisando tu ubicación…' : 'Conectarme'),
      ),
    ],
  );
}

class _Privacy extends StatelessWidget {
  const _Privacy({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: ZColors.raised,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: ZColors.line),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.shield_outlined, color: ZColors.go, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: ZColors.muted,
              fontSize: 14,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Connected, with or without requests nearby.
class WaitingPanel extends StatelessWidget {
  const WaitingPanel({
    super.key,
    required this.requests,
    required this.busy,
    required this.onAccept,
    required this.onDismiss,
    required this.onDisconnect,
  });

  final List<NearbyRequest> requests;
  final bool busy;
  final ValueChanged<String> onAccept;
  final ValueChanged<String> onDismiss;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final first = requests.firstOrNull;
    if (first == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              RadarPulse(size: 72, color: ZColors.go),
              SizedBox(width: 16),
              Expanded(
                child: SheetHeading(
                  'Esperando pedidos',
                  detail:
                      'Te avisaremos cuando alguien cerca pida un taxi. Deja '
                      'Ztaxi abierto para ver los pedidos.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          OutlinedButton(
            onPressed: busy ? null : onDisconnect,
            child: const Text('Desconectarme'),
          ),
        ],
      );
    }
    final trip = first.trip;
    final others = requests.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: ZColors.taxi,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'Nuevo pedido',
                  style: TextStyle(
                    color: ZColors.onTaxi,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'A ${formatDistance(first.distanceMeters.round())} en línea '
                'recta',
                style: const TextStyle(
                  color: ZColors.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        _PassengerSummary(trip: trip),
        if (others > 0) ...[
          const SizedBox(height: 10),
          Text(
            others == 1
                ? 'Hay 1 pedido más cerca.'
                : 'Hay $others pedidos más cerca.',
            style: const TextStyle(color: ZColors.muted),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : () => onAccept(trip.id),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 64)),
          child: Text(
            busy ? 'Aceptando…' : 'Aceptar',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 4),
        TextButton(
          onPressed: busy ? null : () => onDismiss(trip.id),
          style: TextButton.styleFrom(foregroundColor: ZColors.muted),
          child: const Text('Ignorar este pedido'),
        ),
      ],
    );
  }
}

/// The accepted trip, from going to the pickup to the end of the ride.
class DriverTripPanel extends StatelessWidget {
  const DriverTripPanel({
    super.key,
    required this.trip,
    required this.etaSeconds,
    required this.busy,
    required this.onArrived,
    required this.onStart,
    required this.onFinish,
    required this.onCancel,
  });

  final Trip trip;
  final int? etaSeconds;
  final bool busy;
  final VoidCallback onArrived;
  final VoidCallback onStart;
  final VoidCallback onFinish;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final name = trip.passengerName;
    final (title, detail, action, onAction) = switch (trip.status) {
      TripStatus.accepted => (
        'Ve a recoger a $name',
        'El pasajero ve tu taxi en el mapa mientras llegas.',
        'Llegué',
        onArrived,
      ),
      TripStatus.arrived => (
        'Espera a $name',
        'Ya le avisamos que llegaste.',
        'Empezar viaje',
        onStart,
      ),
      _ => (
        'Viaje en curso',
        trip.destination == null
            ? 'El pasajero te dirá a dónde va.'
            : 'Sigue la ruta hasta el destino marcado.',
        'Terminar viaje',
        onFinish,
      ),
    };
    final showEta =
        trip.status == TripStatus.accepted ||
        (trip.status == TripStatus.onBoard && trip.destination != null);
    final eta = showEta ? etaSeconds : null;
    final canCancel =
        trip.status == TripStatus.accepted || trip.status == TripStatus.arrived;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeading(
          title,
          detail: detail,
          trailing:
              eta == null
                  ? null
                  : Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: ZColors.taxi,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      formatDuration(eta),
                      style: const TextStyle(
                        color: ZColors.onTaxi,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ),
        ),
        if (trip.status != TripStatus.onBoard) ...[
          const SizedBox(height: 14),
          _PassengerSummary(trip: trip),
        ],
        if (trip.passengerPhone case final phone?) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => unawaited(callPhone(phone)),
            icon: const Icon(Icons.call_rounded, color: ZColors.go),
            label: const Text('Llamar al pasajero'),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : onAction,
          style: FilledButton.styleFrom(minimumSize: const Size(48, 64)),
          child: Text(
            action,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
        ),
        if (canCancel) ...[
          const SizedBox(height: 4),
          TextButton(
            onPressed: busy ? null : onCancel,
            style: TextButton.styleFrom(foregroundColor: ZColors.danger),
            child: const Text('Cancelar viaje'),
          ),
        ],
        if (trip.status == TripStatus.onBoard) ...[
          const SizedBox(height: 10),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.payments_outlined, size: 18, color: ZColors.muted),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Cobra tu tarifa fija de siempre, en efectivo.',
                  style: TextStyle(color: ZColors.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PassengerSummary extends StatelessWidget {
  const _PassengerSummary({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final reference = trip.reference;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ZColors.raised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ZColors.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xff15372a),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.person_rounded, color: ZColors.go),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trip.passengerName,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                if (reference != null)
                  Text(
                    reference,
                    style: const TextStyle(color: ZColors.ink, height: 1.3),
                  )
                else
                  const Text(
                    'Sin referencia: búscalo en el punto marcado.',
                    style: TextStyle(color: ZColors.muted, height: 1.3),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: ZColors.destination,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        trip.destination == null
                            ? 'Destino: te lo dirá al subir.'
                            : 'Con destino marcado en el mapa.',
                        style: const TextStyle(
                          color: ZColors.muted,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
