import 'package:flutter/material.dart';

import '../data/models.dart';
import 'chat_screen.dart';
import 'note_screen.dart';

/// Opens a chat (or note). [startNodeId] jumps straight to a branch.
Future<void> openChat(BuildContext context, Chat chat, {String? startNodeId}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => chat.isNote
        ? NoteScreen(chatId: chat.id)
        : ChatScreen(chatId: chat.id, startNodeId: startNodeId),
  ));
}
