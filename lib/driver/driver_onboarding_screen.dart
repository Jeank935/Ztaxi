import 'dart:async';
import 'dart:developer';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'driver_application.dart';
import 'driver_onboarding_steps.dart';
import 'driver_repository.dart';
import 'photo_field.dart';
import '../ui/ztaxi_theme.dart';

enum _Step { personal, vehicle, documents, review }

enum _PhotoSlot { profile, license, registration }

/// Driver registration: personal data, vehicle, cooperative, review.
/// Photos are asked only when [DriverRepository.acceptsPhotos] is true.
class DriverOnboardingScreen extends StatefulWidget {
  const DriverOnboardingScreen({
    super.key,
    required this.repository,
    required this.onSubmitted,
    this.onSignOut,
    this.demoMode = false,
    this.pickPhoto = pickPhotoWithImagePicker,
  });

  final DriverRepository repository;

  /// Runs once the registration is saved, to show what comes next. If it
  /// throws, the driver can retry without sending the data again.
  final Future<void> Function() onSubmitted;

  /// Lets a driver who entered with SMS leave the driver account.
  final Future<void> Function()? onSignOut;
  final bool demoMode;
  final PhotoPicker pickPhoto;

  @override
  State<DriverOnboardingScreen> createState() => _DriverOnboardingScreenState();
}

class _DriverOnboardingScreenState extends State<DriverOnboardingScreen> {
  static const _sendFailed =
      'No se pudo enviar el registro. Inténtalo de nuevo.';
  static const _continueFailed =
      'Recibimos tu registro, pero no pudimos continuar. Revisa tu conexión '
      'e inténtalo de nuevo.';

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _make = TextEditingController();
  final _model = TextEditingController();
  final _year = TextEditingController();
  final _plate = TextEditingController();
  final _color = TextEditingController();
  final _cooperative = TextEditingController();
  final _unitNumber = TextEditingController();
  final _scroll = ScrollController();

  DriverPhoto? _photo;
  DriverPhoto? _license;
  DriverPhoto? _registration;
  bool _photoMissing = false;
  bool _sending = false;
  _Step _step = _Step.personal;
  DriverApplication? _reviewed;

  /// True once [_reviewed] is stored, so a retry only runs
  /// [DriverOnboardingScreen.onSubmitted].
  bool _saved = false;

  /// Shown above the buttons, where it does not cover them.
  String? _error;

  bool get _collectPhotos => widget.repository.acceptsPhotos;

  @override
  void dispose() {
    for (final controller in [
      _name,
      _make,
      _model,
      _year,
      _plate,
      _color,
      _cooperative,
      _unitNumber,
    ]) {
      controller.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  bool _currentStepIsValid() {
    final fieldsValid = _form.currentState?.validate() ?? false;
    if (_step != _Step.personal || !_collectPhotos) return fieldsValid;
    setState(() => _photoMissing = _photo == null);
    return fieldsValid && _photo != null;
  }

  void _goTo(_Step step) {
    setState(() {
      _step = step;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    switch (_step) {
      case _Step.personal || _Step.vehicle:
        if (_currentStepIsValid()) _goTo(_Step.values[_step.index + 1]);
      case _Step.documents:
        if (!_currentStepIsValid()) return;
        _reviewed = _buildApplication();
        _saved = false;
        _goTo(_reviewed == null ? _Step.personal : _Step.review);
      case _Step.review:
        final application = _reviewed;
        if (application != null) unawaited(_submit(application));
    }
  }

  void _back() => _goTo(_Step.values[_step.index - 1]);

  // Every step was validated with the same rules, so create() cannot throw
  // here. Null only if a required profile photo is missing.
  DriverApplication? _buildApplication() {
    final photo = _photo;
    if (_collectPhotos && photo == null) return null;
    return DriverApplication.create(
      name: _name.text,
      photo: _collectPhotos ? photo : null,
      make: _make.text,
      model: _model.text,
      year: _year.text,
      plate: _plate.text,
      color: _color.text,
      cooperative: _cooperative.text,
      unitNumber: _unitNumber.text,
      licensePhoto: _collectPhotos ? _license : null,
      registrationPhoto: _collectPhotos ? _registration : null,
    );
  }

  Future<void> _pick(_PhotoSlot slot, PhotoOrigin origin) async {
    final DriverPhoto? photo;
    try {
      photo = await widget.pickPhoto(origin);
    } on PlatformException catch (error, stackTrace) {
      log('Photo picker failed', error: error, stackTrace: stackTrace);
      _showError('No se pudo abrir la cámara o la galería.');
      return;
    }
    if (photo == null || !mounted) return;
    setState(() {
      switch (slot) {
        case _PhotoSlot.profile:
          _photo = photo;
          _photoMissing = false;
        case _PhotoSlot.license:
          _license = photo;
        case _PhotoSlot.registration:
          _registration = photo;
      }
    });
  }

  Future<void> _submit(DriverApplication application) async {
    // Two taps can arrive before the rebuild that disables the button.
    if (_sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      if (!_saved) {
        await widget.repository.submit(application);
        _saved = true;
      }
      // The app may have already moved on once the server confirmed it.
      if (!mounted) return;
      await widget.onSubmitted();
    } on DriverRegistrationException catch (error) {
      _showError(error.message);
    } on Exception catch (error, stackTrace) {
      log('Driver registration failed', error: error, stackTrace: stackTrace);
      _showError(_saved ? _continueFailed : _sendFailed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _showError(String message) {
    if (mounted) setState(() => _error = message);
  }

  Widget _currentStep() => switch ((_step, _reviewed)) {
    (_Step.personal, _) => PersonalStep(
      name: _name,
      photo: _photo,
      photoMissing: _photoMissing,
      onPickPhoto:
          _collectPhotos ? (origin) => _pick(_PhotoSlot.profile, origin) : null,
    ),
    (_Step.vehicle, _) => VehicleStep(
      make: _make,
      model: _model,
      year: _year,
      plate: _plate,
      color: _color,
    ),
    (_Step.documents, _) => DocumentsStep(
      cooperative: _cooperative,
      unitNumber: _unitNumber,
      license: _license,
      registration: _registration,
      photos:
          _collectPhotos
              ? DocumentPhotoActions(
                pickLicense: (origin) => _pick(_PhotoSlot.license, origin),
                pickRegistration:
                    (origin) => _pick(_PhotoSlot.registration, origin),
                removeLicense: () => setState(() => _license = null),
                removeRegistration: () => setState(() => _registration = null),
              )
              : null,
    ),
    (_Step.review, final application?) => ReviewStep(
      application: application,
      showDocuments: _collectPhotos,
      demoMode: widget.demoMode,
    ),
    (_Step.review, null) => const SizedBox.shrink(),
  };

  String get _actionLabel => switch (_step) {
    _Step.personal || _Step.vehicle => 'Continuar',
    _Step.documents => 'Revisar',
    _Step.review => 'Enviar registro',
  };

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == _Step.personal && !_sending,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_sending && _step != _Step.personal) _back();
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Registro de conductor'),
        actions: [
          if (widget.onSignOut case final signOut?)
            TextButton(
              onPressed: _sending ? null : () => unawaited(signOut()),
              child: const Text('Cerrar sesión'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Form(key: _form, child: _currentStep()),
                  ),
                ),
              ),
            ),
            _actions(),
          ],
        ),
      ),
    ),
  );

  Widget _actions() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        Row(
          children: [
            if (_step != _Step.personal) ...[
              TextButton(
                onPressed: _sending ? null : _back,
                child: const Text('Atrás'),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: FilledButton(
                onPressed: _sending ? null : _next,
                child:
                    _sending
                        ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            semanticsLabel: 'Enviando',
                          ),
                        )
                        : Text(_actionLabel),
              ),
            ),
          ],
        ),
        if (widget.demoMode)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Modo demo · el registro no se envía a ningún servidor',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: ZColors.muted),
            ),
          ),
      ],
    ),
  );
}
