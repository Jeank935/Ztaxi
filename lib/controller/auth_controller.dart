import 'dart:async';
import 'dart:developer';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as path;

import '../auth/entry_route.dart';
import '../auth/firebase_phone_auth_service.dart';
import '../driver/car_registration/car_registration_template.dart';
import '../home.dart';
import '../models/user_model/user_model.dart';
import '../views/driver_welcome_screen.dart';
import '../views/live_entry.dart';
import '../views/passenger_profile_screen.dart';
import '../views/phone_login_screen.dart';

/// Sesión y perfil de quien usa la app.
///
/// Pasajeros: cuenta anónima de Firebase, sin pantallas de acceso; solo
/// dicen su nombre y, si quieren, un celular de contacto.
/// Taxistas: entran con su celular verificado por SMS.
class AuthController extends GetxController {
  /// Si Firestore no confirma un guardado en este tiempo, se avisa a la
  /// persona en vez de dejarla esperando (el guardado sigue en cola).
  static const _saveTimeout = Duration(seconds: 15);

  final myUser = UserModel().obs;
  final isProfileUploading = false.obs;
  final isCarEntryUploading = false.obs;

  /// Flujo heredado de registro de conductores (pantalla de decisión).
  bool isLoginAsDriver = false;

  Future<void>? _opening;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _profileSubscription;

  CollectionReference<Map<String, dynamic>> get _users =>
      FirebaseFirestore.instance.collection('users');

  /// Abre la sesión de este teléfono y lleva a la pantalla que corresponde.
  /// Si ya se está abriendo, devuelve la misma operación. Lanza
  /// [FirebaseException] si no hay conexión con el servidor.
  Future<void> openSession() =>
      _opening ??= _openSession().whenComplete(() => _opening = null);

  Future<void> _openSession() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
    if (user == null) throw FirebaseAuthException(code: 'user-not-found');
    final profile = (await _users.doc(user.uid).get()).data();
    if (profile != null) myUser.value = UserModel.fromJson(profile);
    _listenToProfile(user.uid);
    final route = entryRouteFor(
      isAnonymous: user.isAnonymous,
      profile: profile,
    );
    switch (route) {
      case EntryRoute.passengerOnboarding:
        Get.offAll(() => _passengerProfile(isOnboarding: true));
      case EntryRoute.passengerHome:
        Get.offAll(_passengerHome);
      case EntryRoute.driverHome:
        Get.offAll(
          () => DriverWelcomeScreen(
            phoneE164: user.phoneNumber,
            onSignOut: signOut,
          ),
        );
    }
  }

  /// Guarda el nombre del pasajero y su celular de contacto, sin verificar
  /// (`null` lo borra).
  Future<void> savePassengerProfile(String name, String? contactPhone) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw FirebaseAuthException(code: 'no-current-user');
    await _users
        .doc(uid)
        .set({
          'name': name,
          'contact_phone': contactPhone,
        }, SetOptions(merge: true))
        .timeout(_saveTimeout);
  }

  /// Acceso de taxistas con su celular verificado por SMS.
  void openDriverLogin() => Get.to(
    () => PhoneLoginScreen(
      service: FirebasePhoneAuthService(onLateSignIn: openSession),
      copy: PhoneLoginCopy.driver,
      onSignedIn: openSession,
    ),
  );

  /// Cierra la sesión del taxista y vuelve a la entrada como pasajero.
  Future<void> signOut() async {
    await _profileSubscription?.cancel();
    _profileSubscription = null;
    myUser.value = UserModel();
    await FirebaseAuth.instance.signOut();
    Get.offAll(() => const LiveEntry());
  }

  Widget _passengerHome() => HomeScreen(
    onOpenProfile: () => Get.to(() => _passengerProfile(isOnboarding: false)),
    onDriverAccess: openDriverLogin,
  );

  Widget _passengerProfile({required bool isOnboarding}) {
    final user = myUser.value;
    return PassengerProfileScreen(
      isOnboarding: isOnboarding,
      initialName: user.name ?? '',
      initialPhone: user.contactPhone,
      onDriverAccess: isOnboarding ? openDriverLogin : null,
      onSave: (name, phone) async {
        await savePassengerProfile(name, phone);
        // Al editar, la pantalla se cierra sola después de guardar.
        if (isOnboarding) Get.offAll(_passengerHome);
      },
    );
  }

  void _listenToProfile(String uid) {
    unawaited(_profileSubscription?.cancel());
    _profileSubscription = _users.doc(uid).snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        if (data != null) myUser.value = UserModel.fromJson(data);
      },
      onError:
          (Object error) =>
              log('Perfil no disponible: $error', name: 'ztaxi.auth'),
    );
  }

  // --- Registro heredado de conductores (se rehace en la etapa 2) ---

  storeDriverProfile(
    File? selectedImage,
    String name,
    String email, {
    String url = '',
  }) async {
    String urlNew = url;
    if (selectedImage != null) {
      urlNew = await uploadImage(selectedImage);
    }
    String uid = FirebaseAuth.instance.currentUser!.uid;
    FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set({
          'image': urlNew,
          'name': name,
          'email': email,
          'isDriver': true,
        }, SetOptions(merge: true))
        .then((value) {
          isProfileUploading(false);

          Get.off(() => CarRegistrationTemplate());
        });
  }

  Future<bool> uploadCarEntry(Map<String, dynamic> carData) async {
    bool isUploaded = false;
    String uid = FirebaseAuth.instance.currentUser!.uid;

    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(carData, SetOptions(merge: true));

    isUploaded = true;

    return isUploaded;
  }

  uploadImage(File image) async {
    String imageUrl = '';
    String fileName = path.basename(image.path);
    var reference = FirebaseStorage.instance.ref().child('users/$fileName');
    UploadTask uploadTask = reference.putFile(image);
    TaskSnapshot taskSnapshot = await uploadTask.whenComplete(() => null);
    await taskSnapshot.ref.getDownloadURL().then((value) {
      imageUrl = value;
    });
    return imageUrl;
  }

  @override
  void onClose() {
    unawaited(_profileSubscription?.cancel());
    super.onClose();
  }
}
