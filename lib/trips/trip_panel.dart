import 'package:flutter/material.dart';

import '../maps/route_service.dart';
import 'demo_trip.dart';
import 'trip_format.dart';

const _ink = Color(0xff17251f);
const _muted = Color(0xff52615a);
const _surfaceTint = Color(0xfff0f3f0);
const _accent = Color(0xff214e39);
const _pickupGreen = Color(0xff1f9d61);
const _taxiYellow = Color(0xffffc928);

/// Message shown wherever a price could be expected: Zamora works with
/// fixed fares agreed with the driver, so the app never estimates one.
const fareNotice =
    'Pagas al conductor su tarifa fija de siempre. '
    'Ztaxi no calcula ni cobra el precio.';

/// Street route for the selected points.
sealed class RouteState {
  const RouteState();
}

final class RouteLoading extends RouteState {
  const RouteLoading();
}

final class RouteReady extends RouteState {
  const RouteReady(this.route);
  final TripRoute route;
}

final class RouteFailed extends RouteState {
  const RouteFailed(this.message);
  final String message;
}

TextStyle? _title(BuildContext context) => Theme.of(context)
    .textTheme
    .headlineSmall
    ?.copyWith(fontWeight: FontWeight.w800, color: _ink, letterSpacing: -0.3);

class RouteReviewPanel extends StatelessWidget {
  const RouteReviewPanel({
    super.key,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.route,
    required this.onRequest,
    required this.onEdit,
    required this.onRetry,
  });

  final String pickupLabel;
  final String destinationLabel;
  final RouteState route;
  final VoidCallback onRequest;
  final VoidCallback onEdit;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Tu viaje', style: _title(context)),
      const SizedBox(height: 14),
      _Itinerary(pickup: pickupLabel, destination: destinationLabel),
      const SizedBox(height: 16),
      ...switch (route) {
        RouteLoading() => [
          const LinearProgressIndicator(
            minHeight: 4,
            borderRadius: BorderRadius.all(Radius.circular(2)),
          ),
          const SizedBox(height: 10),
          const Text(
            'Calculando la ruta por calles…',
            style: TextStyle(color: _muted),
          ),
        ],
        RouteFailed(:final message) => [
          Text(message, style: const TextStyle(color: Color(0xffa02a24))),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
        RouteReady(:final route) => [
          Row(
            children: [
              _Chip(
                icon: Icons.route_outlined,
                text: formatDistance(route.distanceMeters),
              ),
              const SizedBox(width: 8),
              _Chip(
                icon: Icons.schedule,
                text: formatDuration(route.durationSeconds),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _Notice(icon: Icons.payments_outlined, text: fareNotice),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRequest,
            icon: const Icon(Icons.local_taxi),
            label: const Text('Solicitar Ztaxi de prueba'),
          ),
        ],
      },
      TextButton(onPressed: onEdit, child: const Text('Cambiar puntos')),
    ],
  );
}

class ActiveTripPanel extends StatelessWidget {
  const ActiveTripPanel({
    super.key,
    required this.phase,
    required this.progress,
    required this.canCancel,
    required this.onCancel,
    required this.onDone,
    this.canFinish = false,
    this.onFinish,
  });

  final TripPhase phase;

  /// Progress (0..1) of the current leg, for the progress bar.
  final double progress;
  final bool canCancel;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  /// A ride without a destination is ended by the passenger.
  final bool canFinish;
  final VoidCallback? onFinish;

  @override
  Widget build(BuildContext context) {
    final (title, detail) = switch (phase) {
      SearchingDriver() => (
        'Buscando un conductor…',
        'Simulación: ningún conductor real recibe esta solicitud.',
      ),
      DriverApproaching() => (
        'Tu Ztaxi está en camino',
        'Sigue su recorrido en el mapa. La animación va más rápido.',
      ),
      DriverArrived() => (
        'Tu Ztaxi llegó',
        'Te espera en el punto de recogida.',
      ),
      OnTrip(remainingSeconds: null) => (
        'En viaje',
        'Dile al conductor a dónde vas.',
      ),
      OnTrip() => ('En viaje', 'Vas camino a tu destino.'),
      TripFinished() => ('Llegaste a tu destino', fareNotice),
      TripCancelled() => ('Viaje cancelado', 'No se avisó a ningún conductor.'),
      TripFailed(:final message) => ('No se pudo continuar', message),
    };
    final eta = switch (phase) {
      DriverApproaching(:final etaSeconds) => etaSeconds,
      OnTrip(:final remainingSeconds) => remainingSeconds,
      _ => null,
    };
    final finished =
        phase is TripFinished || phase is TripCancelled || phase is TripFailed;
    final moving =
        phase is DriverApproaching || (phase is OnTrip && eta != null);
    final showDriver = moving || phase is DriverArrived;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (phase is TripFinished) ...[
              const CircleAvatar(
                radius: 16,
                backgroundColor: _pickupGreen,
                foregroundColor: Colors.white,
                child: Icon(Icons.check, size: 20),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(child: Text(title, style: _title(context))),
            if (eta != null) _EtaBadge(seconds: eta),
          ],
        ),
        const SizedBox(height: 6),
        Text(detail, style: const TextStyle(color: _muted, height: 1.35)),
        if (phase is SearchingDriver) ...[
          const SizedBox(height: 14),
          const LinearProgressIndicator(
            minHeight: 4,
            borderRadius: BorderRadius.all(Radius.circular(2)),
          ),
        ],
        if (moving) ...[
          const SizedBox(height: 14),
          LinearProgressIndicator(
            value: progress.clamp(0, 1),
            minHeight: 6,
            color: phase is OnTrip ? _accent : _taxiYellow,
            backgroundColor: const Color(0xffe1e7e3),
            borderRadius: const BorderRadius.all(Radius.circular(3)),
          ),
        ],
        if (showDriver) ...[const SizedBox(height: 16), const _DriverCard()],
        const SizedBox(height: 16),
        if (finished)
          FilledButton(onPressed: onDone, child: const Text('Listo'))
        else if (canFinish)
          FilledButton(
            onPressed: onFinish,
            child: const Text('Llegué a mi destino'),
          )
        else if (canCancel)
          OutlinedButton(
            onPressed: onCancel,
            child: const Text('Cancelar viaje'),
          ),
      ],
    );
  }
}

class _EtaBadge extends StatelessWidget {
  const _EtaBadge({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final minutes = formatDuration(seconds).split(' ').first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            minutes,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
          const Text(
            'min',
            style: TextStyle(color: Color(0xffc9d6cf), fontSize: 11),
          ),
        ],
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffe1e7e3)),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 12,
          offset: Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xff2e6b4f), _ink],
            ),
          ),
          alignment: Alignment.center,
          child: const Text(
            'CP',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Conductor de prueba',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: _ink,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Taxi amarillo · Zamora',
                style: TextStyle(color: _muted, fontSize: 13),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xfffff6d6),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xffd99c00)),
          ),
          child: const Text(
            'ZTX-001',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: _ink,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Pickup → destination with a connector, like a ticket.
class _Itinerary extends StatelessWidget {
  const _Itinerary({required this.pickup, required this.destination});

  final String pickup;
  final String destination;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: _surfaceTint,
      borderRadius: BorderRadius.circular(16),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              const SizedBox(height: 6),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _pickupGreen,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: const Color(0xffc4cec8),
                ),
              ),
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: _ink,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Stop(title: 'Recogida', value: pickup),
                const Divider(height: 18),
                _Stop(title: 'Destino', value: destination),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Stop extends StatelessWidget {
  const _Stop({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 12, color: _muted)),
      Text(
        value,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: _ink,
        ),
      ),
    ],
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: _surfaceTint,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: _accent),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
        ),
      ],
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 20, color: _muted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: _muted, fontSize: 13, height: 1.35),
        ),
      ),
    ],
  );
}
