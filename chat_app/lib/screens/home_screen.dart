import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import 'contacts_screen.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';
import '../services/auth_repository.dart';
import '../services/notification_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _auth = AuthRepository();
  final _currentUser = FirebaseAuth.instance.currentUser!;
  final _firestore = FirebaseFirestore.instance;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _setUserOnlineStatus(true);
    _initializeNotifications();
  }

  void _initializeNotifications() {
    NotificationService().initNotifications();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _setUserOnlineStatus(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _setUserOnlineStatus(true);
    } else {
      _setUserOnlineStatus(false);
    }
  }

  Future<void> _setUserOnlineStatus(bool isOnline) async {
    try {
      await _firestore.collection('users').doc(_currentUser.uid).update({
        'isOnline': isOnline,
        'lastActive': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error al actualizar estado online: $e');
    }
  }

  String _formatMessageTime(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final date = timestamp.toDate();
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays == 0) {
      return DateFormat('HH:mm').format(date);
    } else if (difference.inDays == 1) {
      return 'Ayer';
    } else {
      return DateFormat('dd/MM/yy').format(date);
    }
  }

  Future<void> _acceptRequest(String chatId) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      await _firestore.collection('chats').doc(chatId).update({
        'status': 'accepted',
        'lastMessageTime': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text('Error al aceptar solicitud: $e')),
      );
    }
  }

  Future<void> _declineRequest(String chatId) async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    try {
      await _firestore.collection('chats').doc(chatId).delete();
    } catch (e) {
      scaffoldMessenger.showSnackBar(
        SnackBar(content: Text('Error al rechazar solicitud: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Obtenemos todos los chats donde participa el usuario
    final chatsStream = _firestore
        .collection('chats')
        .where('users', arrayContains: _currentUser.uid)
        .snapshots();

    return StreamBuilder<QuerySnapshot>(
      stream: chatsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            backgroundColor: const Color(0xFF111b21),
            body: Center(
              child: Text(
                'Error de conexión:\n${snapshot.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.redAccent),
              ),
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: Color(0xFF111b21),
            body: Center(child: CircularProgressIndicator(color: Color(0xFF00a884))),
          );
        }

        final allDocs = snapshot.data?.docs ?? [];

        // 1. Filtrar chats aceptados y ordenarlos localmente por fecha
        final activeChats = allDocs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final status = data['status'] as String? ?? 'accepted'; // Retrocompatibilidad
          return status == 'accepted';
        }).toList();

        activeChats.sort((a, b) {
          final dataA = a.data() as Map<String, dynamic>;
          final dataB = b.data() as Map<String, dynamic>;
          final timeA = dataA['lastMessageTime'] as Timestamp?;
          final timeB = dataB['lastMessageTime'] as Timestamp?;
          if (timeA == null) return 1;
          if (timeB == null) return -1;
          return timeB.compareTo(timeA); // Orden descendente
        });

        // 2. Filtrar invitaciones pendientes donde yo soy el receptor
        final pendingRequests = allDocs.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final status = data['status'] as String?;
          final receiverId = data['receiverId'] as String?;
          return status == 'pending' && receiverId == _currentUser.uid;
        }).toList();

        return DefaultTabController(
          length: 2,
          child: Scaffold(
            backgroundColor: const Color(0xFF111b21),
            appBar: AppBar(
              backgroundColor: const Color(0xFF202c33),
              title: StreamBuilder<DocumentSnapshot>(
                stream: _firestore.collection('users').doc(_currentUser.uid).snapshots(),
                builder: (context, userSnapshot) {
                  final data = userSnapshot.data?.data() as Map<String, dynamic>?;
                  final username = data?['username'] as String? ?? '...';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'WhatsApp',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20),
                      ),
                      Text(
                        'Mi ID: @$username',
                        style: const TextStyle(color: Color(0xFF00a884), fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ],
                  );
                },
              ),
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: Colors.white),
                  color: const Color(0xFF202c33),
                  onSelected: (value) {
                    if (value == 'profile') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const ProfileScreen()),
                      );
                    } else if (value == 'logout') {
                      _auth.signOut();
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: 'profile',
                      child: Text('Mi Perfil', style: TextStyle(color: Color(0xFFe9edef))),
                    ),
                    const PopupMenuItem(
                      value: 'logout',
                      child: Text('Cerrar sesión', style: TextStyle(color: Color(0xFFe9edef))),
                    ),
                  ],
                ),
              ],
              bottom: TabBar(
                labelColor: const Color(0xFF00a884),
                unselectedLabelColor: const Color(0xFF8696a0),
                indicatorColor: const Color(0xFF00a884),
                tabs: [
                  const Tab(text: 'CHATS'),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('INVITACIONES'),
                        if (pendingRequests.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: const BoxDecoration(
                              color: Color(0xFF00a884),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${pendingRequests.length}',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ]
                      ],
                    ),
                  ),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                // Vista de Chats Activos
                _buildChatsList(activeChats),
                // Vista de Invitaciones Recibidas
                _buildRequestsList(pendingRequests),
              ],
            ),
            floatingActionButton: FloatingActionButton(
              backgroundColor: const Color(0xFF00a884),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const ContactsScreen()),
                );
              },
              child: const Icon(Icons.chat),
            ),
          ),
        );
      },
    );
  }

  Widget _buildChatsList(List<QueryDocumentSnapshot> activeChats) {
    if (activeChats.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.chat_bubble_outline, size: 64, color: Color(0xFF8696a0)),
            const SizedBox(height: 16),
            const Text(
              'No tienes chats activos',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Pulsa el botón de chat abajo para buscar un ID.',
              style: TextStyle(color: const Color(0xFF8696a0), fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: activeChats.length,
      separatorBuilder: (context, index) => const Divider(
        color: Color(0xFF222d34),
        height: 1,
        indent: 76,
      ),
      itemBuilder: (context, index) {
        final doc = activeChats[index];
        final data = doc.data() as Map<String, dynamic>;
        final usersList = List<String>.from(data['users'] ?? []);
        
        final otherUid = usersList.firstWhere((id) => id != _currentUser.uid, orElse: () => '');
        if (otherUid.isEmpty) return const SizedBox.shrink();

        final namesMap = data['names'] as Map<String, dynamic>? ?? {};
        final photosMap = data['photos'] as Map<String, dynamic>? ?? {};

        final otherName = namesMap[otherUid] ?? 'Usuario';
        final otherPhoto = photosMap[otherUid] ?? '';
        final lastMessage = data['lastMessage'] ?? '';
        final lastMessageTime = data['lastMessageTime'] as Timestamp?;
        final lastSenderId = data['lastSenderId'] ?? '';

        final isMeLastSender = lastSenderId == _currentUser.uid;
        final displayMessage = isMeLastSender ? 'Tú: $lastMessage' : lastMessage;

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          leading: CircleAvatar(
            radius: 26,
            backgroundImage: otherPhoto.isNotEmpty ? NetworkImage(otherPhoto) : null,
            backgroundColor: const Color(0xFF00a884),
            child: otherPhoto.isEmpty
                ? Text(
                    otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          title: Text(
            otherName,
            style: const TextStyle(color: Color(0xFFe9edef), fontSize: 16, fontWeight: FontWeight.w600),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4.0),
            child: Row(
              children: [
                if (isMeLastSender && lastMessage.isNotEmpty) ...[
                  // Determinamos si el último mensaje está leído
                  // (usamos el flag general o asumimos que se actualiza)
                  const Icon(Icons.done_all, color: Color(0xFF53bdeb), size: 16),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    lastMessage.isEmpty ? 'Conversación iniciada' : displayMessage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xFF8696a0), fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          trailing: Text(
            _formatMessageTime(lastMessageTime),
            style: const TextStyle(color: Color(0xFF8696a0), fontSize: 12),
          ),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ChatScreen(
                  chatId: doc.id,
                  otherUserName: otherName,
                  otherUserPhoto: otherPhoto,
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRequestsList(List<QueryDocumentSnapshot> requests) {
    if (requests.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.mail_outline, size: 64, color: Color(0xFF8696a0)),
            const SizedBox(height: 16),
            const Text(
              'No tienes invitaciones',
              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Aquí aparecerán las solicitudes de chat de otros usuarios.',
              style: TextStyle(color: const Color(0xFF8696a0), fontSize: 14),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: requests.length,
      separatorBuilder: (context, index) => const Divider(
        color: Color(0xFF222d34),
        height: 1,
      ),
      itemBuilder: (context, index) {
        final doc = requests[index];
        final data = doc.data() as Map<String, dynamic>;
        final usersList = List<String>.from(data['users'] ?? []);
        
        final otherUid = usersList.firstWhere((id) => id != _currentUser.uid, orElse: () => '');
        if (otherUid.isEmpty) return const SizedBox.shrink();

        final namesMap = data['names'] as Map<String, dynamic>? ?? {};
        final photosMap = data['photos'] as Map<String, dynamic>? ?? {};

        final otherName = namesMap[otherUid] ?? 'Usuario';
        final otherPhoto = photosMap[otherUid] ?? '';

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          leading: CircleAvatar(
            radius: 26,
            backgroundImage: otherPhoto.isNotEmpty ? NetworkImage(otherPhoto) : null,
            backgroundColor: const Color(0xFF00a884),
            child: otherPhoto.isEmpty
                ? Text(
                    otherName.isNotEmpty ? otherName[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  )
                : null,
          ),
          title: Text(
            otherName,
            style: const TextStyle(color: Color(0xFFe9edef), fontSize: 16, fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            'Quiere chatear contigo',
            style: TextStyle(color: Color(0xFF00a884), fontSize: 13),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.close, color: Colors.redAccent),
                onPressed: () => _declineRequest(doc.id),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.check, color: Color(0xFF00a884)),
                onPressed: () => _acceptRequest(doc.id),
              ),
            ],
          ),
        );
      },
    );
  }
}
