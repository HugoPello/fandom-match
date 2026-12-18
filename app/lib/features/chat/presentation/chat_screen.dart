import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../profile/presentation/character_sheet_card.dart';
import 'chat_controller.dart';
import 'chat_time_format.dart';
import 'chat_widgets.dart';
import 'icebreaker_suggestions_bar.dart';
import 'match_detail_sheet.dart';

/// Chat 1:1 en directo de un match.
class ChatScreen extends StatelessWidget {
  const ChatScreen({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context) {
    // La key reinicia borrador, scroll y lecturas al cambiar de conversación.
    return _ChatView(key: ValueKey(matchId), matchId: matchId);
  }
}

enum _ChatMenuAction { viewSheet, unmatch }

class _ChatView extends ConsumerStatefulWidget {
  const _ChatView({required this.matchId, super.key});

  final String matchId;

  @override
  ConsumerState<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_ChatView> {
  /// Mensajes a partir de los cuales la conversación deja de estar "iniciada".
  static const int _icebreakerAutoLimit = 2;

  final _messageController = TextEditingController();
  final _scrollController = ScrollController();

  /// Mensajes ajenos cuya lectura ya se ha solicitado (evita bucles).
  final Set<String> _readRequestedIds = {};
  bool _isMarkingRead = false;
  bool _isSending = false;
  bool _isUnmatching = false;
  String? _lastMessageId;

  /// `null` = automático según el número de mensajes.
  bool? _icebreakersOverride;

  /// Último match resuelto: mantiene la cabecera si el stream falla o termina.
  MatchThreadView? _lastThread;

  @override
  void initState() {
    super.initState();
    ref.listenManual(chatMessagesProvider(widget.matchId), (_, next) {
      if (next case AsyncData(:final value)) {
        _onMessages(value);
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onMessages(List<ChatMessageView> messages) {
    unawaited(_markIncomingRead(messages));
    final newestId = messages.lastOrNull?.id;
    if (newestId != _lastMessageId) {
      _lastMessageId = newestId;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToLatest());
    }
  }

  /// La lista está invertida: el offset 0 es el último mensaje.
  void _scrollToLatest() {
    if (!mounted ||
        !_scrollController.hasClients ||
        _scrollController.offset <= 0) {
      return;
    }
    unawaited(
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOut,
      ),
    );
  }

  Future<void> _markIncomingRead(List<ChatMessageView> messages) async {
    final pending = {
      for (final message in messages)
        if (!message.isMine &&
            !message.isRead &&
            !_readRequestedIds.contains(message.id))
          message.id,
    };
    if (pending.isEmpty || _isMarkingRead) {
      return;
    }

    _isMarkingRead = true;
    _readRequestedIds.addAll(pending);
    try {
      await ref.read(chatGatewayProvider).markMessagesRead(widget.matchId);
    } on Object {
      // No es crítico: se reintentará con la próxima emisión del stream.
      _readRequestedIds.removeAll(pending);
      return;
    } finally {
      _isMarkingRead = false;
    }

    // Mensajes llegados mientras la petición anterior estaba en curso.
    if (mounted) {
      final latest = ref.read(chatMessagesProvider(widget.matchId)).value;
      if (latest != null) {
        unawaited(_markIncomingRead(latest));
      }
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Envía [content] y devuelve si se completó; avisa al usuario si falla.
  Future<bool> _send(String content) async {
    final text = content.trim();
    if (text.isEmpty || _isSending) {
      return false;
    }
    setState(() => _isSending = true);
    try {
      await ref
          .read(chatGatewayProvider)
          .sendMessage(matchId: widget.matchId, content: text);
      return true;
    } on Object {
      if (mounted) {
        _showSnackBar('No se pudo enviar el mensaje. Inténtalo de nuevo.');
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  Future<void> _sendDraft() async {
    final draft = _messageController.text;
    final sent = await _send(draft);
    if (!sent || !mounted) {
      return;
    }
    // Conserva lo que se haya seguido escribiendo durante el envío.
    final current = _messageController.text;
    if (current.startsWith(draft)) {
      final rest = current.substring(draft.length);
      _messageController.value = TextEditingValue(
        text: rest,
        selection: TextSelection.collapsed(offset: rest.length),
      );
    }
  }

  Future<void> _sendIcebreaker(String suggestion) async {
    final sent = await _send(suggestion);
    if (sent && mounted) {
      setState(() => _icebreakersOverride = null);
    }
  }

  Future<void> _openSheet(MatchThreadView thread) async {
    final wantsUnmatch = await showMatchDetailSheet(context, thread: thread);
    if (wantsUnmatch && mounted) {
      await _confirmUnmatch(thread);
    }
  }

  Future<void> _confirmUnmatch(MatchThreadView thread) async {
    final name = thread.otherDisplayName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text('¿Deshacer match con $name?'),
        content: const Text(
          'La conversación desaparecerá para ambos y no podrás recuperarla.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirm-unmatch-button'),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Deshacer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _isUnmatching = true);
    try {
      await ref.read(chatGatewayProvider).unmatch(widget.matchId);
    } on Object {
      if (mounted) {
        setState(() => _isUnmatching = false);
        _showSnackBar('No se pudo deshacer el match. Inténtalo de nuevo.');
      }
      return;
    }
    if (!mounted) {
      return;
    }
    _showSnackBar('Has deshecho el match con $name.');
    // Si el usuario ya salió durante la petición, no se cierra otra ruta.
    if (ModalRoute.of(context)?.isCurrent ?? true) {
      _leaveChat();
    }
  }

  void _leaveChat() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.matches);
    }
  }

  void _retry() {
    ref.invalidate(chatMessagesProvider(widget.matchId));
    if (ref.read(matchesListProvider).hasError) {
      ref.invalidate(matchesListProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final threadAsync = ref.watch(matchThreadViewProvider(widget.matchId));
    final messagesAsync = ref.watch(chatMessagesProvider(widget.matchId));

    final resolved = threadAsync.value;
    if (resolved != null) {
      _lastThread = resolved;
    }
    final thread = _lastThread;
    final isGone =
        threadAsync is AsyncData<MatchThreadView?> &&
        !threadAsync.isLoading &&
        resolved == null &&
        !_isUnmatching;

    final messages = messagesAsync.value;
    final icebreakers = thread?.icebreakers ?? const <String>[];
    final showIcebreakers =
        icebreakers.isNotEmpty &&
        messages != null &&
        (_icebreakersOverride ?? messages.length < _icebreakerAutoLimit);
    final isBusy = _isSending || _isUnmatching;

    return Scaffold(
      appBar: _buildAppBar(thread, isGone: isGone),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: isGone
                ? _CenteredScroll(child: _buildGoneState(thread))
                : Column(
                    children: [
                      Expanded(child: _buildMessages(messagesAsync, thread)),
                      if (showIcebreakers)
                        IcebreakerSuggestionsBar(
                          suggestions: icebreakers,
                          enabled: !isBusy,
                          onSelected: _sendIcebreaker,
                          onDismissed: () =>
                              setState(() => _icebreakersOverride = false),
                        ),
                      _MessageComposer(
                        controller: _messageController,
                        isSending: _isSending,
                        enabled: !isBusy,
                        onSend: _sendDraft,
                        icebreakersVisible: showIcebreakers,
                        onToggleIcebreakers:
                            icebreakers.isEmpty || messages == null
                            ? null
                            : () => setState(
                                () => _icebreakersOverride = !showIcebreakers,
                              ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
    MatchThreadView? thread, {
    required bool isGone,
  }) {
    if (thread == null) {
      return AppBar(title: Text(isGone ? 'Chat no disponible' : 'Chat'));
    }
    final canAct = !isGone && !_isUnmatching;
    return AppBar(
      titleSpacing: 0,
      title: InkWell(
        key: const Key('chat-header'),
        borderRadius: BorderRadius.circular(14),
        onTap: canAct ? () => _openSheet(thread) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              CharacterAvatar(
                displayName: thread.otherDisplayName,
                avatarUrl: thread.otherProfile.avatarUrl,
                size: 38,
                accentColor: AppColors.matchAccent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      thread.otherDisplayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'Chat · ${thread.compatibilityPercent}% afinidad',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.secondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (canAct) ...[
          IconButton(
            key: const Key('chat-sheet-button'),
            tooltip: 'Ver ficha',
            onPressed: () => _openSheet(thread),
            icon: const Icon(Icons.badge_outlined),
          ),
          PopupMenuButton<_ChatMenuAction>(
            key: const Key('chat-menu-button'),
            tooltip: 'Opciones',
            color: AppColors.surfaceElevated,
            onSelected: (action) => switch (action) {
              _ChatMenuAction.viewSheet => _openSheet(thread),
              _ChatMenuAction.unmatch => _confirmUnmatch(thread),
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ChatMenuAction.viewSheet,
                child: Text('Ver ficha'),
              ),
              PopupMenuItem(
                value: _ChatMenuAction.unmatch,
                child: Text(
                  'Deshacer match',
                  style: TextStyle(color: AppColors.error),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildGoneState(MatchThreadView? thread) {
    return ChatStateMessage(
      icon: Icons.heart_broken_rounded,
      accentColor: AppColors.matchAccent,
      title: 'Este match no está disponible',
      message: thread == null
          ? 'No encontramos esta conversación. Si acabáis de hacer match, '
                'puede tardar unos segundos en aparecer.'
          : 'La conversación con ${thread.otherDisplayName} se ha cerrado.',
      actions: [
        if (thread == null)
          OutlinedButton.icon(
            onPressed: () => ref.invalidate(matchesListProvider),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reintentar'),
          ),
        FilledButton(
          key: const Key('chat-gone-back-button'),
          onPressed: _leaveChat,
          child: const Text('Volver'),
        ),
      ],
    );
  }

  Widget _buildMessages(
    AsyncValue<List<ChatMessageView>> messagesAsync,
    MatchThreadView? thread,
  ) {
    final messages = messagesAsync.value;
    final hasError = messagesAsync.hasError && !messagesAsync.isLoading;

    if (messages == null) {
      if (!hasError) {
        return const Center(child: CircularProgressIndicator());
      }
      return _CenteredScroll(
        child: ChatStateMessage(
          icon: Icons.cloud_off_rounded,
          accentColor: AppColors.error,
          title: 'No pudimos cargar los mensajes',
          message: 'Comprueba tu conexión e inténtalo de nuevo.',
          actions: [
            FilledButton.icon(
              key: const Key('chat-retry-button'),
              onPressed: _retry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        if (hasError) _ConnectionLostStrip(onRetry: _retry),
        Expanded(
          child: messages.isEmpty
              ? _CenteredScroll(
                  child: ChatStateMessage(
                    icon: Icons.forum_rounded,
                    accentColor: AppColors.secondary,
                    title: '¡Que empiece la aventura!',
                    message: thread == null || thread.icebreakers.isEmpty
                        ? 'Escribe el primer mensaje de la conversación.'
                        : 'Rompe el hielo con ${thread.otherDisplayName}: '
                              'envía una sugerencia con un toque.',
                  ),
                )
              : ListView.separated(
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final message = messages[messages.length - 1 - index];
                    return _MessageBubble(
                      key: ValueKey('message-${message.id}'),
                      message: message,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

/// Centra el contenido y permite desplazarlo si no cabe (teclado abierto).
class _CenteredScroll extends StatelessWidget {
  const _CenteredScroll({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(child: child));
}

class _ConnectionLostStrip extends StatelessWidget {
  const _ConnectionLostStrip({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.error.withValues(alpha: 0.14),
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Conexión en directo interrumpida',
              style: TextStyle(color: AppColors.textPrimary, fontSize: 13),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, super.key});

  final ChatMessageView message;

  @override
  Widget build(BuildContext context) {
    final isMine = message.isMine;
    final maxWidth = (MediaQuery.sizeOf(context).width * 0.78).clamp(
      0.0,
      420.0,
    );

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMine ? AppColors.primary : AppColors.surfaceElevated,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isMine ? 16 : 4),
            bottomRight: Radius.circular(isMine ? 4 : 16),
          ),
          border: isMine ? null : Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: isMine
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Text(
              message.content,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatMessageTime(message.createdAt),
                  style: TextStyle(
                    color: isMine ? Colors.white70 : AppColors.textMuted,
                    fontSize: 11,
                  ),
                ),
                if (isMine) ...[
                  const SizedBox(width: 4),
                  _ReadReceipt(isRead: message.isRead),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadReceipt extends StatelessWidget {
  const _ReadReceipt({required this.isRead});

  final bool isRead;

  @override
  Widget build(BuildContext context) {
    final label = isRead ? 'Leído' : 'Enviado';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Icon(
        isRead ? Icons.done_all_rounded : Icons.done_rounded,
        size: 15,
        color: isRead ? Colors.white : Colors.white70,
        semanticLabel: label,
      ),
    );
  }
}

/// Limita por unidades UTF-16: nunca supera el límite de caracteres de SQL.
class _MaxLengthFormatter extends TextInputFormatter {
  const _MaxLengthFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.length <= kMaxChatMessageLength) {
      return newValue;
    }
    if (oldValue.text.length == kMaxChatMessageLength) {
      return oldValue;
    }
    // No parte un par sustituto (emoji) por la mitad.
    final lastUnit = text.codeUnitAt(kMaxChatMessageLength - 1);
    final splitsPair = lastUnit >= 0xD800 && lastUnit <= 0xDBFF;
    final end = kMaxChatMessageLength - (splitsPair ? 1 : 0);
    return TextEditingValue(
      text: text.substring(0, end),
      selection: TextSelection.collapsed(
        offset: newValue.selection.end.clamp(0, end),
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.isSending,
    required this.enabled,
    required this.onSend,
    required this.icebreakersVisible,
    required this.onToggleIcebreakers,
  });

  static const int _counterThreshold = 1800;

  final TextEditingController controller;
  final bool isSending;
  final bool enabled;
  final VoidCallback onSend;
  final bool icebreakersVisible;

  /// `null` si no hay sugerencias disponibles.
  final VoidCallback? onToggleIcebreakers;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 10, 12, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final length = value.text.length;
          final canSend = enabled && value.text.trim().isNotEmpty;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    key: const Key('chat-icebreakers-toggle'),
                    tooltip: icebreakersVisible
                        ? 'Ocultar sugerencias'
                        : 'Ver sugerencias',
                    onPressed: onToggleIcebreakers,
                    isSelected: icebreakersVisible,
                    color: AppColors.secondary,
                    icon: const Icon(Icons.auto_awesome_rounded),
                  ),
                  Expanded(
                    child: TextField(
                      key: const Key('chat-message-field'),
                      controller: controller,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: const [_MaxLengthFormatter()],
                      decoration: const InputDecoration(
                        hintText: 'Escribe un mensaje...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    key: const Key('chat-send-button'),
                    tooltip: 'Enviar',
                    onPressed: canSend ? onSend : null,
                    icon: isSending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.4),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
              if (length >= _counterThreshold)
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 4),
                  child: Text(
                    '$length/$kMaxChatMessageLength',
                    key: const Key('chat-length-counter'),
                    style: TextStyle(
                      fontSize: 11,
                      color: length >= kMaxChatMessageLength
                          ? AppColors.clashAccent
                          : AppColors.textMuted,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
