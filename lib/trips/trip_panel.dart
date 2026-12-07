import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../maps/route_service.dart';
import '../ui/ztaxi_theme.dart';
import '../ui/ztaxi_widgets.dart';
import 'trip.dart';
import 'trip_controller.dart';
import 'trip_format.dart';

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
      const SheetHeading('Tu viaje'),
      const SizedBox(height: 14),
      _Itinerary(pickup: pickupLabel, destination: destinationLabel),
      const SizedBox(height: 14),
      ...switch (route) {
        RouteLoading() => [
          const LinearProgressIndicator(
            minHeight: 4,
            borderRadius: BorderRadius.all(Radius.circular(2)),
          ),
          const SizedBox(height: 10),
          const Text(
            'Calculando la ruta por calles…',
            style: TextStyle(color: ZColors.muted),
          ),
        ],
        RouteFailed(:final message) => [
          NoticeCard(text: message, tone: NoticeTone.problem),
        ],
        RouteReady(:final route) => [
          Row(
            children: [
              Expanded(
                child: _Metric(
                  icon: Icons.schedule_rounded,
                  value: formatDuration(route.durationSeconds),
                  label: 'en auto',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Metric(
                  icon: Icons.route_rounded,
                  value: formatDistance(route.distanceMeters),
                  label: 'por calles',
                ),
              ),
            ],
          ),
        ],
      },
      if (route is! RouteLoading) ...[
        const SizedBox(height: 14),
        const _FareNote(text: fareNotice),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onRequest,
          icon: const Icon(Icons.local_taxi_rounded),
          label: const Text('Pedir Ztaxi'),
        ),
      ],
      if (route is RouteFailed)
        TextButton(onPressed: onRetry, child: const Text('Reintentar')),
      const SizedBox(height: 4),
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
    this.driver,
    this.notice,
    this.simulated = true,
  });

  final TripPhase phase;

  /// Progress (0..1) of the current leg, for the progress bar.
  final double progress;
  final bool canCancel;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  /// A simulated ride without a route is ended by the passenger.
  final bool canFinish;
  final VoidCallback? onFinish;

  /// The assigned driver, once a taxi accepted.
  final TripDriver? driver;

  /// A problem to show next to the trip, e.g. a failed cancellation.
  final String? notice;

  /// The demo simulates the taxi; the texts say so.
  final bool simulated;

  (String, String) _texts() => switch (phase) {
    SearchingDriver() when simulated => (
      'Buscando un conductor…',
      'Simulación: ningún conductor real recibe esta solicitud.',
    ),
    SearchingDriver() => (
      'Buscando un taxi…',
      'Avisamos primero a los taxis más cercanos. Si nadie acepta en 3 '
          'minutos, te lo diremos.',
    ),
    DriverApproaching(etaSeconds: null) when simulated => (
      'Tu Ztaxi está en camino',
      'Simulación de llegada. El taxi aparecerá en el punto de recogida.',
    ),
    DriverApproaching() when simulated => (
      'Tu Ztaxi está en camino',
      'Sigue su recorrido en el mapa. La animación va más rápido.',
    ),
    DriverApproaching() => (
      'Tu taxi está en camino',
      'Sigue su recorrido en el mapa.',
    ),
    DriverArrived() => (
      simulated ? 'Tu Ztaxi llegó' : 'Tu taxi llegó',
      'Te espera en el punto de recogida.',
    ),
    OnTrip(hasDestination: false) => (
      'En viaje',
      'Dile al conductor a dónde vas.',
    ),
    OnTrip() => ('En viaje', 'Vas camino a tu destino.'),
    TripFinished() => ('Llegaste a tu destino', fareNotice),
    TripCancelled(byDriver: true) => (
      'El taxista canceló el viaje',
      'Puedes pedir otro taxi.',
    ),
    TripCancelled() => (
      'Viaje cancelado',
      simulated
          ? 'No se avisó a ningún conductor.'
          : 'Ya no estás pidiendo un taxi.',
    ),
    TripFailed(:final message) => ('No se pudo continuar', message),
  };

  @override
  Widget build(BuildContext context) {
    final (title, detail) = _texts();
    final eta = switch (phase) {
      DriverApproaching(:final etaSeconds) => etaSeconds,
      OnTrip(:final remainingSeconds) => remainingSeconds,
      _ => null,
    };
    final moving = switch (phase) {
      DriverApproaching() => !simulated || eta != null,
      OnTrip(:final hasDestination) => hasDestination && !canFinish,
      _ => false,
    };
    final assigned = driver;
    final showDriver =
        assigned != null &&
        (phase is DriverApproaching ||
            phase is DriverArrived ||
            phase is OnTrip);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        switch (phase) {
          SearchingDriver() => Row(
            children: [
              const RadarPulse(size: 72),
              const SizedBox(width: 16),
              Expanded(child: SheetHeading(title, detail: detail)),
            ],
          ),
          TripFinished() ||
          TripCancelled() ||
          TripFailed() => _Outcome(phase: phase, title: title, detail: detail),
          _ => SheetHeading(
            title,
            detail: detail,
            trailing: eta == null ? null : _EtaBadge(seconds: eta),
          ),
        },
        if (notice case final text?) ...[
          const SizedBox(height: 12),
          NoticeCard(text: text, tone: NoticeTone.problem),
        ],
        if (moving) ...[
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: progress.clamp(0, 1),
            minHeight: 8,
            color: phase is OnTrip ? ZColors.go : ZColors.taxi,
            backgroundColor: ZColors.line,
            borderRadius: const BorderRadius.all(Radius.circular(4)),
          ),
        ],
        if (showDriver) ...[
          const SizedBox(height: 16),
          DriverCard(driver: assigned, highlightPlate: phase is DriverArrived),
        ],
        const SizedBox(height: 16),
        if (phase is TripFinished ||
            phase is TripCancelled ||
            phase is TripFailed)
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

/// How the trip ended, with a big round sign.
class _Outcome extends StatelessWidget {
  const _Outcome({
    required this.phase,
    required this.title,
    required this.detail,
  });

  final TripPhase phase;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (phase) {
      TripFinished() => (Icons.check_rounded, ZColors.go),
      TripFailed() => (Icons.priority_high_rounded, ZColors.danger),
      _ => (Icons.close_rounded, ZColors.muted),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 32),
          ),
        ),
        const SizedBox(height: 14),
        SheetHeading(title, detail: detail),
      ],
    );
  }
}

/// Minutes left, big enough to read at a glance.
class _EtaBadge extends StatelessWidget {
  const _EtaBadge({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final minutes = formatDuration(seconds).split(' ').first;
    return Semantics(
      label: 'Faltan ${formatDuration(seconds)}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minWidth: 64),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: ZColors.taxi,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              minutes,
              style: const TextStyle(
                color: ZColors.onTaxi,
                fontSize: 28,
                fontWeight: FontWeight.w900,
                height: 1,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'min',
              style: TextStyle(
                color: ZColors.onTaxi,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A plate drawn like a plate, the quickest way to spot the right car.
class PlateBadge extends StatelessWidget {
  const PlateBadge({super.key, required this.plate, this.large = false});

  final String plate;
  final bool large;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Placa $plate',
    excludeSemantics: true,
    child: Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 16 : 10,
        vertical: large ? 8 : 5,
      ),
      decoration: BoxDecoration(
        color: ZColors.ink,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: ZColors.taxi, width: 3),
      ),
      child: Text(
        plate,
        style: TextStyle(
          color: ZColors.night,
          fontWeight: FontWeight.w900,
          letterSpacing: 1.5,
          fontSize: large ? 24 : 16,
          height: 1.1,
        ),
      ),
    ),
  );
}

/// Name, vehicle, unit and plate of the assigned taxi, with a call button
/// when the driver has a phone.
class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.driver,
    this.highlightPlate = false,
  });

  final TripDriver driver;

  /// The taxi is here: the plate is what the passenger looks for.
  final bool highlightPlate;

  String get _initials {
    final words = driver.name.trim().split(RegExp(r'\s+'));
    final letters = [
      for (final word in words.take(2))
        if (word.isNotEmpty) word[0].toUpperCase(),
    ];
    return letters.isEmpty ? '?' : letters.join();
  }

  @override
  Widget build(BuildContext context) {
    final phone = driver.phone;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ZColors.raised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: ZColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (highlightPlate) ...[
            const Text(
              'Busca esta placa',
              style: TextStyle(color: ZColors.muted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: PlateBadge(plate: driver.plate, large: true),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: ZColors.taxi,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  _initials,
                  style: const TextStyle(
                    color: ZColors.onTaxi,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      driver.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${driver.vehicle} ${driver.color.toLowerCase()}',
                      style: const TextStyle(color: ZColors.ink, fontSize: 14),
                    ),
                    Text(
                      'Unidad ${driver.unit} · ${driver.cooperative}',
                      style: const TextStyle(
                        color: ZColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (!highlightPlate) ...[
                const SizedBox(width: 8),
                PlateBadge(plate: driver.plate),
              ],
            ],
          ),
          if (phone != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => unawaited(callPhone(phone)),
              icon: const Icon(Icons.call_rounded, color: ZColors.go),
              label: const Text('Llamar al taxista'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Opens the phone app with [phone] ready to call.
Future<void> callPhone(String phone) async {
  await launchUrl(Uri(scheme: 'tel', path: phone));
}

/// Pickup → destination with a connector, like a ticket.
class _Itinerary extends StatelessWidget {
  const _Itinerary({required this.pickup, required this.destination});

  final String pickup;
  final String destination;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
    decoration: BoxDecoration(
      color: ZColors.raised,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: ZColors.line),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              const SizedBox(height: 5),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ZColors.go, width: 4),
                ),
              ),
              Expanded(
                child: Container(
                  width: 2,
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  color: ZColors.line,
                ),
              ),
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: ZColors.destination,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 5),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Stop(title: 'Recogida', value: pickup),
                const Divider(height: 20),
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
      Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: ZColors.muted,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ],
  );
}

/// A big number with what it measures, e.g. "9 min · en auto".
class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value, required this.label});

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: ZColors.raised,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: ZColors.line),
    ),
    child: Row(
      children: [
        Icon(icon, size: 22, color: ZColors.taxi),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 18,
                  height: 1.1,
                ),
              ),
              Text(
                label,
                style: const TextStyle(color: ZColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _FareNote extends StatelessWidget {
  const _FareNote({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Icon(Icons.payments_outlined, size: 20, color: ZColors.muted),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(
            color: ZColors.muted,
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ),
    ],
  );
}
