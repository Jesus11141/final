import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'chat_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _currentUser = FirebaseAuth.instance.currentUser!;
  final _firestore = FirebaseFirestore.instance;
  final _searchController = TextEditingController();

  bool _loading = false;
  bool _hasSearched = false;
  Map<String, dynamic>? _searchedUser;
  String? _errorMessage;
  String? _currentUserUsername;

  @override
  void initState() {
    super.initState();
    _fetchCurrentUserUsername();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchCurrentUserUsername() async {
    try {
      final doc = await _firestore.collection('users').doc(_currentUser.uid).get();
      if (doc.exists && mounted) {
        setState(() {
          _currentUserUsername = doc.data()?['username'] as String?;
        });
      }
    } catch (e) {
      debugPrint('Error al obtener username propio: $e');
    }
  }

  String _getChatId(String uid1, String uid2) {
    return uid1.compareTo(uid2) < 0 ? '${uid1}_$uid2' : '${uid2}_$uid1';
  }

  Future<void> _searchFriend() async {
    final queryText = _searchController.text.trim().toLowerCase();
    if (queryText.isEmpty) return;

    setState(() {
      _loading = true;
      _hasSearched = false;
      _errorMessage = null;
      _searchedUser = null;
    });

    if (_currentUserUsername != null && queryText == _currentUserUsername) {
      setState(() {
        _errorMessage = 'No puedes buscarte a ti mismo.';
        _loading = false;
      });
      return;
    }

    try {
      final query = await _firestore
          .collection('users')
          .where('username', isEqualTo: queryText)
          .get();

      if (mounted) {
        setState(() {
          _loading = false;
          _hasSearched = true;
          if (query.docs.isNotEmpty) {
            _searchedUser = query.docs.first.data();
          } else {
            _searchedUser = null;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = 'Error al realizar la búsqueda: $e';
        });
      }
    }
  }

  Future<void> _sendChatRequest(String chatId, String otherUid, String otherName, String otherPhoto) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      await _firestore.collection('chats').doc(chatId).set({
        'users': [_currentUser.uid, otherUid],
        'names': {
          _currentUser.uid: _currentUser.displayName ?? 'Usuario',
          otherUid: otherName,
        },
        'photos': {
          _currentUser.uid: _currentUser.photoURL ?? '',
          otherUid: otherPhoto,
        },
        'status': 'pending',
        'senderId': _currentUser.uid,
        'receiverId': otherUid,
        'lastMessage': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'lastSenderId': '',
      }, SetOptions(merge: true));
    } catch (e) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text('Error al enviar solicitud: $e')),
      );
    }
  }

  Future<void> _acceptRequestAndOpenChat(String chatId, String otherName, String otherPhoto) async {
    final navigator = Navigator.of(context);
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      await _firestore.collection('chats').doc(chatId).update({
        'status': 'accepted',
        'lastMessageTime': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        navigator.pushReplacement(
          MaterialPageRoute(
            builder: (context) => ChatScreen(
              chatId: chatId,
              otherUserName: otherName,
              otherUserPhoto: otherPhoto,
            ),
          ),
        );
      }
    } catch (e) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text('Error al aceptar solicitud: $e')),
      );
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
        title: const Text(
          'Buscar amigo',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(color: Color(0xFFe9edef)),
                    onSubmitted: (_) => _searchFriend(),
                    decoration: InputDecoration(
                      labelText: 'ID de usuario de tu amigo',
                      labelStyle: const TextStyle(color: Color(0xFF00a884)),
                      hintText: 'ej: pedro_99',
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
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _searchFriend,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00a884),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.search, color: Colors.white),
                  ),
                ),
              ],
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent, fontSize: 14),
              ),
            ],
            const SizedBox(height: 24),
            Expanded(
              child: Center(
                child: _loading
                    ? const CircularProgressIndicator(color: Color(0xFF00a884))
                    : _hasSearched
                        ? (_searchedUser != null
                            ? _buildUserCard()
                            : _buildUserNotFound())
                        : _buildInitialView(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInitialView() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.search, size: 80, color: const Color(0x4D8696A0)),
        const SizedBox(height: 16),
        const Text(
          'Encuentra a tus amigos',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Escribe el ID de usuario exacto de tu amigo (sin el @) y presiona buscar para iniciar una conversación.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF8696a0), fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildUserNotFound() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.person_off_outlined, size: 80, color: const Color(0x66FF5252)),
        const SizedBox(height: 16),
        const Text(
          'Usuario no encontrado',
          style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Asegúrate de haber escrito el ID correctamente. Recuerda que no debe incluir espacios ni la letra @.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF8696a0), fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildUserCard() {
    final otherUid = _searchedUser!['uid'] as String;
    final name = _searchedUser!['name'] as String? ?? 'Usuario';
    final photo = _searchedUser!['photoUrl'] as String? ?? '';
    final username = _searchedUser!['username'] as String? ?? '';
    final chatId = _getChatId(_currentUser.uid, otherUid);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF202c33),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF2a3942)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 40,
            backgroundImage: photo.isNotEmpty ? NetworkImage(photo) : null,
            backgroundColor: const Color(0xFF00a884),
            child: photo.isEmpty
                ? Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: const TextStyle(fontSize: 28, color: Colors.white, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          const SizedBox(height: 16),
          Text(
            name,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            '@$username',
            style: const TextStyle(color: Color(0xFF00a884), fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 24),
          
          // Escuchar reactivamente el estado de la conversación con este usuario
          StreamBuilder<DocumentSnapshot>(
            stream: _firestore.collection('chats').doc(chatId).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const CircularProgressIndicator(color: Color(0xFF00a884));
              }

              final exists = snapshot.data?.exists ?? false;
              if (!exists) {
                // No hay chat creado -> botón para enviar solicitud
                return ElevatedButton.icon(
                  onPressed: () => _sendChatRequest(chatId, otherUid, name, photo),
                  icon: const Icon(Icons.person_add),
                  label: const Text('Enviar invitación'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00a884),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }

              final data = snapshot.data!.data() as Map<String, dynamic>;
              final status = data['status'] as String? ?? 'accepted'; // Retrocompatibilidad
              final senderId = data['senderId'] as String? ?? '';

              if (status == 'accepted') {
                // Ya se aceptó la solicitud -> ir directo al chat
                return ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                        builder: (context) => ChatScreen(
                          chatId: chatId,
                          otherUserName: name,
                          otherUserPhoto: photo,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.chat_bubble),
                  label: const Text('Iniciar conversación'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00a884),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }

              // Si es 'pending', evaluar quién es el emisor y quién el receptor
              if (senderId == _currentUser.uid) {
                // Yo envié la invitación y está pendiente
                return OutlinedButton.icon(
                  onPressed: null, // Deshabilitado
                  icon: const Icon(Icons.hourglass_empty, color: Color(0xFF8696a0)),
                  label: const Text('Invitación pendiente', style: TextStyle(color: Color(0xFF8696a0))),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    side: const BorderSide(color: Color(0xFF2a3942)),
                  ),
                );
              } else {
                // El otro usuario me envió la invitación a mí -> botón para aceptar e ir al chat
                return ElevatedButton.icon(
                  onPressed: () => _acceptRequestAndOpenChat(chatId, name, photo),
                  icon: const Icon(Icons.check),
                  label: const Text('Aceptar invitación'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00a884),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
