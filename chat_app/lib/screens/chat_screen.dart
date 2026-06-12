import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';

class ChatScreen extends StatefulWidget {
  final String chatId;
  final String otherUserName;
  final String otherUserPhoto;

  const ChatScreen({
    super.key,
    required this.chatId,
    required this.otherUserName,
    required this.otherUserPhoto,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _firestore = FirebaseFirestore.instance;
  final _user = FirebaseAuth.instance.currentUser!;
  late final String _otherUid;

  @override
  void initState() {
    super.initState();
    // Extraer el UID del otro usuario del ID del chat (ej: uidA_uidB)
    _otherUid = widget.chatId.split('_').firstWhere((id) => id != _user.uid, orElse: () => '');
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatLastActive(Timestamp? timestamp) {
    if (timestamp == null) return 'desconectado';
    final date = timestamp.toDate();
    final now = DateTime.now();
    final difference = now.difference(date);
    
    final timeStr = DateFormat('HH:mm').format(date);
    if (difference.inDays == 0 && now.day == date.day) {
      return 'últ. vez hoy a las $timeStr';
    } else if (difference.inDays <= 1 && now.day - 1 == date.day) {
      return 'últ. vez ayer a las $timeStr';
    } else {
      final dateStr = DateFormat('dd/MM/yy').format(date);
      return 'últ. vez el $dateStr a las $timeStr';
    }
  }

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();

    final timestamp = FieldValue.serverTimestamp();

    // 1. Guardar el mensaje en la subcolección del chat con read: false
    await _firestore
        .collection('chats')
        .doc(widget.chatId)
        .collection('messages')
        .add({
      'text': text,
      'senderId': _user.uid,
      'senderName': _user.displayName ?? 'Usuario',
      'senderPhoto': _user.photoURL ?? '',
      'timestamp': timestamp,
      'read': false, // Por defecto no leído
    });

    // 2. Actualizar el último mensaje en el documento padre del chat
    await _firestore.collection('chats').doc(widget.chatId).update({
      'lastMessage': text,
      'lastMessageTime': timestamp,
      'lastSenderId': _user.uid,
    });

    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _markMessagesAsRead(List<QueryDocumentSnapshot> docs) {
    // Filtrar mensajes no leídos del otro usuario
    final unreadDocs = docs.where((doc) {
      final data = doc.data() as Map<String, dynamic>;
      final senderId = data['senderId'] as String? ?? '';
      final read = data['read'] as bool? ?? false;
      return senderId != _user.uid && !read;
    }).toList();

    if (unreadDocs.isNotEmpty) {
      final batch = _firestore.batch();
      for (var doc in unreadDocs) {
        batch.update(doc.reference, {'read': true});
      }
      batch.commit().catchError((e) {
        debugPrint('Error al marcar mensajes como leídos: $e');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0b141a),
      appBar: AppBar(
        backgroundColor: const Color(0xFF202c33),
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundImage: widget.otherUserPhoto.isNotEmpty ? NetworkImage(widget.otherUserPhoto) : null,
              backgroundColor: const Color(0xFF00a884),
              child: widget.otherUserPhoto.isEmpty
                  ? Text(
                      widget.otherUserName.isNotEmpty ? widget.otherUserName[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 14, color: Colors.white, fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.otherUserName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  
                  // Escuchar reactivamente el estado de conexión del otro usuario
                  StreamBuilder<DocumentSnapshot>(
                    stream: _firestore.collection('users').doc(_otherUid).snapshots(),
                    builder: (context, userSnapshot) {
                      if (userSnapshot.hasError || !userSnapshot.hasData || !userSnapshot.data!.exists) {
                        return const Text(
                          'desconectado',
                          style: TextStyle(color: Color(0xFF8696a0), fontSize: 11),
                        );
                      }

                      final data = userSnapshot.data!.data() as Map<String, dynamic>;
                      final isOnline = data['isOnline'] as bool? ?? false;
                      final lastActive = data['lastActive'] as Timestamp?;

                      return Text(
                        isOnline ? 'en línea' : _formatLastActive(lastActive),
                        style: TextStyle(
                          color: isOnline ? const Color(0xFF00a884) : const Color(0xFF8696a0),
                          fontSize: 11,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _firestore
                  .collection('chats')
                  .doc(widget.chatId)
                  .collection('messages')
                  .orderBy('timestamp')
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Text(
                        'Error al cargar mensajes:\n${snapshot.error}\n\nPor favor, verifica las reglas de seguridad de Firestore.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.redAccent, fontSize: 15),
                      ),
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF00a884)));
                }

                final docs = snapshot.data?.docs ?? [];
                
                // Marcar mensajes recibidos como leídos de forma reactiva
                if (docs.isNotEmpty) {
                  _markMessagesAsRead(docs);
                }

                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_outline, size: 48, color: Color(0xFF8696a0)),
                        const SizedBox(height: 12),
                        const Text(
                          'Los mensajes están cifrados de extremo a extremo',
                          style: TextStyle(color: Color(0xFF8696a0), fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Envía un mensaje para comenzar la conversación.',
                          style: TextStyle(color: Color(0xB38696A0), fontSize: 11),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final data = docs[index].data() as Map<String, dynamic>;
                    final isMe = data['senderId'] == _user.uid;
                    final read = data['read'] as bool? ?? false;
                    final time = data['timestamp'] != null
                        ? DateFormat('HH:mm').format((data['timestamp'] as Timestamp).toDate())
                        : '';
                    return _MessageBubble(
                      text: data['text'] ?? '',
                      senderName: data['senderName'] ?? '',
                      senderPhoto: data['senderPhoto'] ?? '',
                      time: time,
                      isMe: isMe,
                      read: read,
                    );
                  },
                );
              },
            ),
          ),
          _InputBar(controller: _controller, onSend: _sendMessage),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final String text, senderName, senderPhoto, time;
  final bool isMe;
  final bool read;

  const _MessageBubble({
    required this.text,
    required this.senderName,
    required this.senderPhoto,
    required this.time,
    required this.isMe,
    required this.read,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            CircleAvatar(
              radius: 14,
              backgroundImage: senderPhoto.isNotEmpty ? NetworkImage(senderPhoto) : null,
              backgroundColor: const Color(0xFF00a884),
              child: senderPhoto.isEmpty
                  ? Text(
                      senderName.isNotEmpty ? senderName[0].toUpperCase() : '?',
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    )
                  : null,
            ),
            const SizedBox(width: 6),
          ],
          Container(
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
            decoration: BoxDecoration(
              color: isMe ? const Color(0xFF005c4b) : const Color(0xFF202c33),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(10),
                topRight: const Radius.circular(10),
                bottomLeft: Radius.circular(isMe ? 10 : 2),
                bottomRight: Radius.circular(isMe ? 2 : 10),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isMe)
                  Text(
                    senderName,
                    style: const TextStyle(color: Color(0xFF00a884), fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                Text(text, style: const TextStyle(color: Color(0xFFe9edef), fontSize: 14)),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(time, style: const TextStyle(color: Color(0xFF8696a0), fontSize: 10)),
                    if (isMe) ...[
                      const SizedBox(width: 4),
                      Icon(
                        Icons.done_all,
                        color: read ? const Color(0xFF53bdeb) : const Color(0xFF8696a0),
                        size: 14,
                      ),
                    ]
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;

  const _InputBar({required this.controller, required this.onSend});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF202c33),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              style: const TextStyle(color: Color(0xFFe9edef)),
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: 'Escribe un mensaje...',
                hintStyle: const TextStyle(color: Color(0xFF8696a0)),
                filled: true,
                fillColor: const Color(0xFF2a3942),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onSend,
            child: Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: Color(0xFF00a884), shape: BoxShape.circle),
              child: const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
