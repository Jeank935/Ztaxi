import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'driver_application.dart';
import 'photo_field.dart';
import '../ui/ztaxi_theme.dart';

const _mutedText = ZColors.muted;
const _fieldGap = SizedBox(height: 12);

class StepHeader extends StatelessWidget {
  const StepHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.progress,
  });

  final String title;
  final String subtitle;
  final String? progress;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (progress case final text?)
        Text(text, style: const TextStyle(color: _mutedText, fontSize: 13)),
      const SizedBox(height: 4),
      Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(color: _mutedText)),
      const SizedBox(height: 20),
    ],
  );
}

/// A text field that cannot grow past [maxLength] characters.
Widget _textField(
  TextEditingController controller,
  String label,
  FormFieldValidator<String> validator, {
  required int maxLength,
  TextCapitalization capitalization = TextCapitalization.sentences,
  TextInputAction action = TextInputAction.next,
  TextInputType? keyboardType,
  List<String>? autofillHints,
}) => TextFormField(
  controller: controller,
  textCapitalization: capitalization,
  textInputAction: action,
  keyboardType: keyboardType,
  autofillHints: autofillHints,
  inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
  decoration: InputDecoration(labelText: label),
  validator: validator,
);

class PersonalStep extends StatelessWidget {
  const PersonalStep({
    super.key,
    required this.name,
    required this.photo,
    required this.photoMissing,
    required this.onPickPhoto,
  });

  final TextEditingController name;
  final DriverPhoto? photo;
  final bool photoMissing;

  /// Null when this registration does not ask for photos.
  final ValueChanged<PhotoOrigin>? onPickPhoto;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const StepHeader(
        progress: 'Paso 1 de 3',
        title: 'Tus datos',
        subtitle: 'Así te verán los pasajeros.',
      ),
      _textField(
        name,
        'Nombre completo',
        DriverValidators.name,
        maxLength: DriverFieldLimits.name,
        capitalization: TextCapitalization.words,
        autofillHints: const [AutofillHints.name],
      ),
      if (onPickPhoto case final pick?) ...[
        const SizedBox(height: 20),
        PhotoField(
          label: 'Foto de perfil',
          helperText: 'Una foto clara de tu rostro.',
          photo: photo,
          onPick: pick,
          errorText: photoMissing ? 'Agrega una foto tuya.' : null,
        ),
      ],
    ],
  );
}

class VehicleStep extends StatelessWidget {
  const VehicleStep({
    super.key,
    required this.make,
    required this.model,
    required this.year,
    required this.plate,
    required this.color,
  });

  final TextEditingController make;
  final TextEditingController model;
  final TextEditingController year;
  final TextEditingController plate;
  final TextEditingController color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const StepHeader(
        progress: 'Paso 2 de 3',
        title: 'Tu vehículo',
        subtitle: 'Los datos del taxi que vas a conducir.',
      ),
      _vehicleField(make, 'Marca', 'Escribe la marca.'),
      _fieldGap,
      _vehicleField(model, 'Modelo', 'Escribe el modelo.'),
      _fieldGap,
      TextFormField(
        controller: year,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.next,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: const InputDecoration(labelText: 'Año'),
        validator: DriverValidators.year,
      ),
      _fieldGap,
      TextFormField(
        controller: plate,
        textCapitalization: TextCapitalization.characters,
        textInputAction: TextInputAction.next,
        inputFormatters: [LengthLimitingTextInputFormatter(8)],
        decoration: const InputDecoration(
          labelText: 'Placa',
          hintText: 'ZAB-1234',
        ),
        validator: DriverValidators.plate,
      ),
      _fieldGap,
      _vehicleField(color, 'Color', 'Escribe el color.'),
    ],
  );

  Widget _vehicleField(
    TextEditingController controller,
    String label,
    String requiredMessage,
  ) => _textField(
    controller,
    label,
    (value) => DriverValidators.vehicleText(value, requiredMessage),
    maxLength: DriverFieldLimits.vehicleText,
  );
}

class DocumentsStep extends StatelessWidget {
  const DocumentsStep({
    super.key,
    required this.cooperative,
    required this.unitNumber,
    required this.license,
    required this.registration,
    this.photos,
  });

  final TextEditingController cooperative;
  final TextEditingController unitNumber;
  final DriverPhoto? license;
  final DriverPhoto? registration;

  /// Null when this registration does not ask for photos.
  final DocumentPhotoActions? photos;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepHeader(
        progress: 'Paso 3 de 3',
        title: photos == null ? 'Tu cooperativa' : 'Cooperativa y documentos',
        subtitle:
            'Confirmaremos tus datos con tu cooperativa antes de que '
            'recibas viajes.',
      ),
      _textField(
        cooperative,
        'Cooperativa',
        DriverValidators.cooperative,
        maxLength: DriverFieldLimits.cooperative,
        capitalization: TextCapitalization.words,
      ),
      _fieldGap,
      _textField(
        unitNumber,
        'Número de unidad',
        DriverValidators.unitNumber,
        maxLength: DriverFieldLimits.unitNumber,
        capitalization: TextCapitalization.characters,
        action: TextInputAction.done,
      ),
      if (photos case final actions?) ...[
        const SizedBox(height: 20),
        const Text(
          'Las fotos de los documentos son opcionales.',
          style: TextStyle(color: _mutedText),
        ),
        const SizedBox(height: 12),
        PhotoField(
          label: 'Licencia de conducir',
          photo: license,
          onPick: actions.pickLicense,
          onRemove: actions.removeLicense,
        ),
        const SizedBox(height: 20),
        PhotoField(
          label: 'Matrícula del vehículo',
          photo: registration,
          onPick: actions.pickRegistration,
          onRemove: actions.removeRegistration,
        ),
      ],
    ],
  );
}

/// What the documents step can do with its two optional photos.
class DocumentPhotoActions {
  const DocumentPhotoActions({
    required this.pickLicense,
    required this.pickRegistration,
    required this.removeLicense,
    required this.removeRegistration,
  });

  final ValueChanged<PhotoOrigin> pickLicense;
  final ValueChanged<PhotoOrigin> pickRegistration;
  final VoidCallback removeLicense;
  final VoidCallback removeRegistration;
}

class ReviewStep extends StatelessWidget {
  const ReviewStep({
    super.key,
    required this.application,
    required this.showDocuments,
    required this.demoMode,
  });

  final DriverApplication application;

  /// Whether the registration asked for document photos.
  final bool showDocuments;
  final bool demoMode;

  @override
  Widget build(BuildContext context) {
    final vehicle = application.vehicle;
    final documents = [
      if (application.licensePhoto != null) 'Licencia',
      if (application.registrationPhoto != null) 'Matrícula',
    ];
    final photo = application.photo;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const StepHeader(
          title: 'Revisa tu registro',
          subtitle: 'Confirma que los datos estén correctos antes de enviar.',
        ),
        Row(
          children: [
            ClipOval(
              child:
                  photo == null
                      ? const Icon(Icons.person_outline, size: 56)
                      : Image.memory(
                        photo.bytes,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, _, _) =>
                                const Icon(Icons.person_outline, size: 56),
                      ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                application.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _row('Vehículo', '${vehicle.make} ${vehicle.model} ${vehicle.year}'),
        _row('Placa', vehicle.plate),
        _row('Color', vehicle.color),
        _row('Cooperativa', application.cooperative),
        _row('Número de unidad', application.unitNumber),
        if (showDocuments)
          _row(
            'Documentos',
            documents.isEmpty ? 'Ninguno' : documents.join(', '),
          ),
        if (demoMode)
          const Padding(
            padding: EdgeInsets.only(top: 16),
            child: Text(
              'Modo demo: el registro se guarda solo mientras la app está '
              'abierta y nadie lo revisa.',
              style: TextStyle(color: _mutedText),
            ),
          ),
      ],
    );
  }

  Widget _row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _mutedText, fontSize: 13)),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}
