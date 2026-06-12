import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_repository.dart';

class SetupProfileScreen extends StatefulWidget {
  const SetupProfileScreen({super.key});

  @override
  State<SetupProfileScreen> createState() => _SetupProfileScreenState();
}

class _SetupProfileScreenState extends State<SetupProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _auth = AuthRepository();
  final _currentUser = FirebaseAuth.instance.currentUser!;
  final _firestore = FirebaseFirestore.instance;

  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  // Valida que el nombre de usuario cumpla con los requisitos
  String? _validateUsername(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Por favor ingresa un ID de usuario';
    }
    final trimmed = value.trim();
    if (trimmed.length < 3) {
      return 'El ID debe tener al menos 3 caracteres';
    }
    if (trimmed.length > 20) {
      return 'El ID no puede tener más de 20 caracteres';
    }
    // Permitir letras minusculas, numeros y guiones bajos (_)
    final validCharacters = RegExp(r'^[a-z0-9_]+$');
    if (!validCharacters.hasMatch(trimmed)) {
      return 'Usa solo letras minúsculas, números y guiones bajos (_)';
    }
    return null;
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final username = _usernameController.text.trim().toLowerCase();
    
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      // 1. Verificar si el nombre de usuario ya está tomado por otro usuario
      final query = await _firestore
          .collection('users')
          .where('username', isEqualTo: username)
          .get();

      final exists = query.docs.any((doc) => doc.id != _currentUser.uid);

      if (exists) {
        setState(() {
          _errorMessage = 'Este ID de usuario ya está en uso. Elige otro.';
          _loading = false;
        });
        return;
      }

      // 2. Guardar en Firestore con el nombre de usuario configurado
      await _firestore.collection('users').doc(_currentUser.uid).set({
        'uid': _currentUser.uid,
        'name': _currentUser.displayName ?? 'Usuario',
        'email': _currentUser.email ?? '',
        'photoUrl': _currentUser.photoURL ?? '',
        'username': username,
        'lastActive': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // Nota: El OnboardingGate en main.dart se actualizará reactivamente
      // al detectar el campo 'username' en el documento y cambiará la pantalla.
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al guardar el perfil: $e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF111b21),
      appBar: AppBar(
        backgroundColor: const Color(0xFF202c33),
        title: const Text('Configura tu Perfil', style: TextStyle(color: Colors.white)),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white),
            onPressed: () => _auth.signOut(),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 50,
                    backgroundImage: _currentUser.photoURL != null 
                        ? NetworkImage(_currentUser.photoURL!) 
                        : null,
                    backgroundColor: const Color(0xFF00a884),
                    child: _currentUser.photoURL == null 
                        ? const Icon(Icons.person, size: 50, color: Colors.white) 
                        : null,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    '¡Hola, ${_currentUser.displayName ?? 'Usuario'}!',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Elige un ID de usuario único. Tus amigos usarán este ID para buscarte y poder chatear contigo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF8696a0), fontSize: 14),
                  ),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _usernameController,
                    style: const TextStyle(color: Color(0xFFe9edef)),
                    decoration: InputDecoration(
                      labelText: 'ID de usuario',
                      labelStyle: const TextStyle(color: Color(0xFF00a884)),
                      hintText: 'ej: mi_usuario_123',
                      hintStyle: const TextStyle(color: Color(0xFF8696a0)),
                      prefixText: '@ ',
                      prefixStyle: const TextStyle(color: Color(0xFF00a884), fontWeight: FontWeight.bold),
                      filled: true,
                      fillColor: const Color(0xFF202c33),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF2a3942)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF2a3942)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF00a884), width: 2),
                      ),
                      errorBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Colors.redAccent),
                      ),
                    ),
                    validator: _validateUsername,
                    enabled: !_loading,
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 14),
                    ),
                  ],
                  const SizedBox(height: 32),
                  _loading
                      ? const Center(child: CircularProgressIndicator(color: Color(0xFF00a884)))
                      : ElevatedButton(
                          onPressed: _saveProfile,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF00a884),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            elevation: 2,
                          ),
                          child: const Text(
                            'Guardar y continuar',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                          ),
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
