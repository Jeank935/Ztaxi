import 'dart:async';
import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../auth/entry_route.dart';
import '../auth/firebase_phone_auth_service.dart';
import '../driver/driver_home_screen.dart';
import '../driver/driver_onboarding_screen.dart';
import '../driver/driver_shift.dart';
import '../driver/firestore_driver_repository.dart';
import '../driver/verification_pending_screen.dart';
import '../home.dart';
import '../maps/location_service.dart';
import '../maps/position_tracker.dart';
import '../maps/route_service.dart';
import '../models/user_model/user_model.dart';
import '../trips/firestore_trips.dart';
import '../trips/trip.dart';
import '../views/live_entry.dart';
import '../views/passenger_profile_screen.dart';
import '../views/phone_login_screen.dart';

/// Sesión y perfil de quien usa la app.
///
/// Pasajeros: cuenta anónima de Firebase, sin pantallas de acceso; solo
/// dicen su nombre y, si quieren, un celular de contacto.
/// Taxistas: entran con su celular verificado por SMS, se registran y
/// esperan a que un administrador los apruebe.
class AuthController extends GetxController {
  /// Si Firestore no confirma un guardado en este tiempo, se avisa a la
  /// persona en vez de dejarla esperando (el guardado sigue en cola).
  static const _saveTimeout = Duration(seconds: 15);

  final myUser = UserModel().obs;

  /// The profile as stored, for the driver card passengers see.
  Map<String, dynamic>? _profile;

  /// One route service for the whole app, so its rate limit and cache are
  /// shared between screens.
  final _routes = OsrmRouteService();

  Future<void>? _opening;
  EntryRoute? _route;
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
    _profile = profile;
    if (profile != null) myUser.value = UserModel.fromJson(profile);
    final route = entryRouteFor(
      isAnonymous: user.isAnonymous,
      profile: profile,
    );
    _route = route;
    _listenToProfile(user);
    _show(route, user);
  }

  void _show(EntryRoute route, User user) {
    _route = route;
    switch (route) {
      case EntryRoute.passengerOnboarding:
        Get.offAll(() => _passengerProfile(isOnboarding: true));
      case EntryRoute.passengerHome:
        Get.offAll(_passengerHome);
      case EntryRoute.driverRegistration:
        Get.offAll(
          () => DriverOnboardingScreen(
            repository: FirestoreDriverRepository(),
            onSubmitted: openSession,
            onSignOut: signOut,
          ),
        );
      case EntryRoute.driverPending:
        Get.offAll(() => VerificationPendingScreen(onSignOut: signOut));
      case EntryRoute.driverHome:
        Get.offAll(() => _driverHome(user));
    }
  }

  Widget _driverHome(User user) {
    final card = TripDriver.fromProfile(_profile, phone: user.phoneNumber);
    if (card == null) {
      // An approved driver always has a full registration; if an
      // administrator edited it by hand, ask for it again.
      return DriverOnboardingScreen(
        repository: FirestoreDriverRepository(),
        onSubmitted: openSession,
        onSignOut: signOut,
      );
    }
    final trips = FirestoreTrips();
    return DriverHomeScreen(
      shift: DriverShift(
        trips: trips,
        availability: FirestoreTaxiAvailability(),
        tracker: const DevicePositionTracker(),
        routes: _routes,
        card: card,
      ),
      onSignOut: signOut,
      onOpenSettings: const DeviceLocationService().openSettings,
    );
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
    _route = null;
    _profile = null;
    myUser.value = UserModel();
    await FirebaseAuth.instance.signOut();
    Get.offAll(() => const LiveEntry());
  }

  Widget _passengerHome() => HomeScreen(
    onOpenProfile: () => Get.to(() => _passengerProfile(isOnboarding: false)),
    onDriverAccess: openDriverLogin,
    routeService: _routes,
    trips: FirestoreTrips(
      passenger:
          () => PassengerIdentity(
            name: myUser.value.name ?? '',
            phone: myUser.value.contactPhone,
          ),
    ),
    nearbyTaxis: FirestoreNearbyTaxis(),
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

  void _listenToProfile(User user) {
    unawaited(_profileSubscription?.cancel());
    _profileSubscription = _users.doc(user.uid).snapshots().listen(
      (snapshot) {
        final data = snapshot.data();
        _profile = data;
        if (data != null) myUser.value = UserModel.fromJson(data);
        final metadata = snapshot.metadata;
        if (!metadata.hasPendingWrites && !metadata.isFromCache) {
          _followDriverStatus(user, data);
        }
      },
      onError:
          (Object error) =>
              log('Perfil no disponible: $error', name: 'ztaxi.auth'),
    );
  }

  /// Cuando el servidor confirma un cambio en el estado del taxista (se
  /// guardó su registro, un administrador lo aprobó o le retiró la
  /// aprobación), su pantalla cambia sola. No se usan datos del caché del
  /// teléfono, que pueden estar viejos.
  void _followDriverStatus(User user, Map<String, dynamic>? profile) {
    if (user.isAnonymous) return;
    final next = entryRouteFor(isAnonymous: false, profile: profile);
    if (next != _route) _show(next, user);
  }

  @override
  void onClose() {
    unawaited(_profileSubscription?.cancel());
    super.onClose();
  }
}
