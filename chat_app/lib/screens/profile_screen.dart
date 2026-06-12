import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _currentUser = FirebaseAuth.instance.currentUser!;
  final _firestore = FirebaseFirestore.instance;

  bool _loading = false;
  String? _errorMessage;
  String? _username;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    setState(() => _loading = true);
    try {
      final doc = await _firestore.collection('users').doc(_currentUser.uid).get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _nameController.text = data['name'] as String? ?? '';
          _username = data['username'] as String? ?? '';
        });
      }
    } catch (e) {
      setState(() => _errorMessage = 'Error al cargar perfil: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final newName = _nameController.text.trim();
    final navigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    try {
      // 1. Actualizar el nombre en el perfil del usuario
      await _firestore.collection('users').doc(_currentUser.uid).update({
        'name': newName,
      });

      // 2. Propagar el cambio de nombre a todos sus chats activos
      final chatQuery = await _firestore
          .collection('chats')
          .where('users', arrayContains: _currentUser.uid)
          .get();

      if (chatQuery.docs.isNotEmpty) {
        final batch = _firestore.batch();
        for (var doc in chatQuery.docs) {
          batch.update(doc.reference, {
            'names.${_currentUser.uid}': newName,
          });
        }
        await batch.commit();
      }

      scaffoldMessenger.showSnackBar(
        const SnackBar(content: Text('Perfil actualizado correctamente')),
      );

      if (mounted) {
        navigator.pop();
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Error al guardar cambios: $e';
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
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Perfil', style: TextStyle(color: Colors.white)),
      ),
      body: _loading && _nameController.text.isEmpty
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF00a884)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24.0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Foto de perfil
                        Center(
                          child: CircleAvatar(
                            radius: 60,
                            backgroundImage: _currentUser.photoURL != null
                                ? NetworkImage(_currentUser.photoURL!)
                                : null,
                            backgroundColor: const Color(0xFF00a884),
                            child: _currentUser.photoURL == null
                                ? const Icon(Icons.person, size: 60, color: Colors.white)
                                : null,
                          ),
                        ),
                        const SizedBox(height: 32),
                        
                        // ID de usuario (bloqueado/no editable)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFF202c33),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF2a3942)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'ID de usuario (no modificable)',
                                style: TextStyle(color: Color(0xFF8696a0), fontSize: 12),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _username != null ? '@$_username' : '@...',
                                style: const TextStyle(
                                  color: Color(0xFF00a884),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Campo Nombre de Mostrar (editable)
                        TextFormField(
                          controller: _nameController,
                          style: const TextStyle(color: Color(0xFFe9edef)),
                          decoration: InputDecoration(
                            labelText: 'Nombre',
                            labelStyle: const TextStyle(color: Color(0xFF00a884)),
                            hintText: 'Tu nombre para mostrar',
                            hintStyle: const TextStyle(color: Color(0xFF8696a0)),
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
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'El nombre no puede estar vacío';
                            }
                            if (value.trim().length > 30) {
                              return 'El nombre es demasiado largo (máx. 30)';
                            }
                            return null;
                          },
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
                        const SizedBox(height: 40),
                        
                        _loading
                            ? const Center(child: CircularProgressIndicator(color: Color(0xFF00a884)))
                            : ElevatedButton(
                                onPressed: _saveProfile,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF00a884),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 16),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: const Text(
                                  'Guardar cambios',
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
