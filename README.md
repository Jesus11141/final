# Proyecto Chat App (WebSocket + Flutter Firebase)

Este repositorio contiene dos proyectos independientes de mensajería en tiempo real:

1. **Servidor y Cliente Web Básico (WebSocket Nativo):**
   * Ubicado en la raíz y en la carpeta `/public`.
   * Desarrollado en Node.js con la librería `ws`.
   * Servidor HTTP local en el puerto 3000.

2. **Aplicación Móvil Profesional (Flutter + Firebase):**
   * Ubicada en la carpeta `/chat_app`.
   * Integración con Firebase Authentication (Google Sign-In), Cloud Firestore y Cloud Messaging (FCM).
   * Funcionalidades: Chat individual 1-a-1, envío y aceptación de solicitudes de chat, estado de presencia reactivo (en línea/última vez), confirmación de lectura en tiempo real (palomitas azules) y soporte para notificaciones push en dispositivos móviles.
