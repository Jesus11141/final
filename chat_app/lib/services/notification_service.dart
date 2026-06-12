import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  final _fcm = FirebaseMessaging.instance;
  final _firestore = FirebaseFirestore.instance;

  // Solicitar permisos y obtener el token FCM
  Future<void> initNotifications() async {
    try {
      // 1. Solicitar permisos (obligatorio para iOS y Android 13+)
      NotificationSettings settings = await _fcm.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.authorized) {
        debugPrint('Permisos de notificaciones concedidos por el usuario.');
      } else {
        debugPrint('Permisos de notificaciones rechazados.');
      }

      // 2. Obtener el FCM Token del dispositivo
      // En Web, requestPermission requiere a veces una clave VAPID, pero para móviles no es necesaria
      String? token;
      if (kIsWeb) {
        // Para web se requiere una VAPID Key. Si no está configurada, no la cargamos.
        // token = await _fcm.getToken(vapidKey: 'TU_CLAVE_VAPID_DE_FIREBASE');
      } else {
        token = await _fcm.getToken();
      }

      if (token != null) {
        debugPrint('FCM Token obtenido: $token');
        await _saveTokenToFirestore(token);
      }

      // 3. Escuchar si el token cambia y actualizarlo en Firestore
      _fcm.onTokenRefresh.listen((newToken) async {
        debugPrint('FCM Token refrescado: $newToken');
        await _saveTokenToFirestore(newToken);
      });

      // 4. Configurar escuchas de mensajes en primer plano (Foreground)
      _setupForegroundNotificationListener();
    } catch (e) {
      debugPrint('Error al inicializar notificaciones: $e');
    }
  }

  // Guardar el token en el documento del usuario en Firestore
  Future<void> _saveTokenToFirestore(String token) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null) {
      try {
        await _firestore.collection('users').doc(currentUser.uid).update({
          'fcmToken': token,
        });
        debugPrint('FCM Token guardado en Firestore.');
      } catch (e) {
        debugPrint('Error al guardar token en Firestore (el usuario podría no tener el documento creado aún): $e');
      }
    }
  }

  // Configurar escuchas cuando la app está abierta (primer plano)
  void _setupForegroundNotificationListener() {
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      debugPrint('Mensaje recibido en primer plano: ${message.notification?.title}');
      
      // Aquí el mensaje llega pero el sistema no muestra el banner por defecto (ya que la app está abierta)
      // Se podría mostrar un diálogo local, una barra informativa (SnackBar) o sonar un tono.
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('La app se abrió desde una notificación: ${message.data}');
      // Aquí se puede manejar la redirección del usuario al chat específico
    });
  }
}
