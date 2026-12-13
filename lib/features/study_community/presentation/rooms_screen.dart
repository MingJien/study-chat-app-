import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../core/widgets/app_surfaces.dart';
import '../../../core/widgets/section_filters.dart';
import '../../realtime_chat/data/chat_repository.dart' show roomInviteId;

import '../data/room_repository.dart';
import '../domain/study_room_models.dart';
import 'create_room_screen.dart';
import 'room_detail_screen.dart';
import 'study_community_decorations.dart';
import 'study_room_card.dart';

enum _RoomFilter { all, owned, invitations }

enum _RoomSection { yours, discover }

class RoomsScreen extends StatefulWidget {
  const RoomsScreen({
    super.key,
    required this.repository,
    required this.currentUserId,
    this.onOpenDiscussion,
    this.onOpenProfile,
    this.onOpenDirectMessage,
    this.loadFriendUids,
  });

  final RoomRepository repository;
  final String currentUserId;
  final OpenRoomDiscussion? onOpenDiscussion;
  final OpenUserProfile? onOpenProfile;
  final OpenDirectMessage? onOpenDirectMessage;
  final Future<Set<String>> Function()? loadFriendUids;

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  final _searchController = TextEditingController();
  _RoomFilter _filter = _RoomFilter.all;
  _RoomSection _section = _RoomSection.yours;

  @override
  void initState() {
    super.initState();
    if (widget.repository.loadStatus == RoomsLoadStatus.idle) {
      widget.repository.loadRooms();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _openCreateRoom() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => CreateRoomScreen(
          repository: widget.repository,
          currentUserId: widget.currentUserId,
          onOpenDiscussion: widget.onOpenDiscussion,
          onOpenProfile: widget.onOpenProfile,
          onOpenDirectMessage: widget.onOpenDirectMessage,
          loadFriendUids: widget.loadFriendUids,
        ),
      ),
    );
  }

  void _openRoom(StudyRoom room) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => RoomDetailScreen(
          room: room,
          repository: widget.repository,
          currentUserId: widget.currentUserId,
          onOpenDiscussion: widget.onOpenDiscussion,
          onOpenProfile: widget.onOpenProfile,
          onOpenDirectMessage: widget.onOpenDirectMessage,
          loadFriendUids: widget.loadFriendUids,
        ),
      ),
    );
  }

  Future<void> _requestByCode() async {
    final controller = TextEditingController();
    var busy = false;
    String? trackedCode;
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AnimatedBuilder(
          animation: widget.repository,
          builder: (dialogContext, _) => StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              final theme = Theme.of(dialogContext);
              final colors = theme.colorScheme;
              final code = controller.text.trim();
              final pending = widget.repository.hasJoinRequest(
                code,
                widget.currentUserId,
              );
              final hasInvitation = widget.repository.hasInvitationIndex(code);
              Future<void> submitRequest() async {
                if (busy) return;
                busy = true;
                setDialogState(() {});
                try {
                  await widget.repository.requestRoomByCode(
                    code,
                    currentUserId: widget.currentUserId,
                  );
                  if (!dialogContext.mounted || !mounted) {
                    return;
                  }
                  widget.repository.trackCodeRequest(
                    code,
                    currentUserId: widget.currentUserId,
                  );
                  trackedCode = code;
                  setDialogState(() {});
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Đã gửi yêu cầu. Nếu mã hợp lệ, chủ phòng sẽ xem xét.',
                      ),
                    ),
                  );
                } catch (_) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Không thể gửi yêu cầu. Vui lòng kiểm tra mã và thử lại.',
                        ),
                      ),
                    );
                  }
                } finally {
                  busy = false;
                  if (dialogContext.mounted) {
                    setDialogState(() {});
                  }
                }
              }

              return AlertDialog(
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 24,
                ),
                contentPadding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                backgroundColor: colors.surfaceContainerLowest,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                title: Text(
                  'Gửi yêu cầu bằng mã phòng',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                content: SizedBox(
                  width: 440,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Nhập mã phòng do chủ phòng chia sẻ để gửi yêu cầu tham gia.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: controller,
                          autocorrect: false,
                          onSubmitted: (_) => submitRequest(),
                          onChanged: (_) {
                            if (trackedCode != null &&
                                trackedCode != controller.text.trim()) {
                              widget.repository.stopTrackingCodeRequest(
                                trackedCode!,
                              );
                              trackedCode = null;
                            }
                            setDialogState(() {});
                          },
                          decoration: const InputDecoration(
                            labelText: 'Mã phòng',
                            hintText: 'room_...',
                            prefixIcon: Icon(
                              PhosphorIconsRegular.key,
                              size: 18,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              minimumSize: const Size(0, 38),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: busy
                                ? null
                                : () async {
                                    busy = true;
                                    setDialogState(() {});
                                    try {
                                      await widget.repository
                                          .refreshCodeRequestStatus(
                                            code,
                                            currentUserId: widget.currentUserId,
                                          );
                                      trackedCode = code;
                                    } catch (_) {
                                      if (dialogContext.mounted) {
                                        ScaffoldMessenger.of(
                                          dialogContext,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Không thể kiểm tra yêu cầu. Vui lòng thử lại.',
                                            ),
                                          ),
                                        );
                                      }
                                    } finally {
                                      busy = false;
                                      if (dialogContext.mounted) {
                                        setDialogState(() {});
                                      }
                                    }
                                  },
                            icon: const Icon(
                              PhosphorIconsRegular.arrowsClockwise,
                              size: 16,
                            ),
                            label: const Text('Kiểm tra trạng thái'),
                          ),
                        ),
                        if (pending) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: 0.5,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  PhosphorIconsRegular.hourglassHigh,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Chờ duyệt',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        if (hasInvitation || pending) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (hasInvitation)
                                TextButton(
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          busy = true;
                                          setDialogState(() {});
                                          try {
                                            await widget.repository
                                                .declineRoomInvitation(
                                                  code,
                                                  currentUserId:
                                                      widget.currentUserId,
                                                );
                                          } catch (_) {
                                            if (dialogContext.mounted) {
                                              ScaffoldMessenger.of(
                                                dialogContext,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Không thể cập nhật lời mời. Vui lòng thử lại.',
                                                  ),
                                                ),
                                              );
                                            }
                                          } finally {
                                            busy = false;
                                            if (dialogContext.mounted) {
                                              setDialogState(() {});
                                            }
                                          }
                                        },
                                  child: const Text('Từ chối lời mời'),
                                ),
                              if (pending)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: colors.error,
                                  ),
                                  onPressed: busy
                                      ? null
                                      : () async {
                                          busy = true;
                                          setDialogState(() {});
                                          try {
                                            await widget.repository
                                                .cancelJoinRequest(
                                                  code,
                                                  currentUserId:
                                                      widget.currentUserId,
                                                );
                                            if (dialogContext.mounted) {
                                              setDialogState(() {});
                                            }
                                          } catch (_) {
                                            if (dialogContext.mounted) {
                                              ScaffoldMessenger.of(
                                                dialogContext,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Không thể cập nhật yêu cầu. Vui lòng thử lại.',
                                                  ),
                                                ),
                                              );
                                            }
                                          } finally {
                                            busy = false;
                                            if (dialogContext.mounted) {
                                              setDialogState(() {});
                                            }
                                          }
                                        },
                                  child: const Text('Hủy yêu cầu'),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Đóng'),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                    onPressed: busy ? null : submitRequest,
                    child: const Text('Gửi yêu cầu'),
                  ),
                ],
              );
            },
          ),
        ),
      );
    } finally {
      if (trackedCode != null) {
        widget.repository.stopTrackingCodeRequest(trackedCode!);
      }
      controller.dispose();
    }
  }

  bool _isJoinedOrOwned(StudyRoom room) {
    return room.ownerId == widget.currentUserId ||
        widget.repository.memberOf(room.roomId, widget.currentUserId) != null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cộng đồng'),
        actions: [
          IconButton(
            tooltip: 'Nhập mã phòng',
            onPressed: _requestByCode,
            icon: const Icon(PhosphorIconsRegular.key),
          ),
          IconButton(
            tooltip: 'Tạo phòng',
            onPressed: _openCreateRoom,
            icon: const Icon(PhosphorIconsRegular.plus),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: widget.repository,
        builder: (context, child) {
          return switch (widget.repository.loadStatus) {
            RoomsLoadStatus.idle ||
            RoomsLoadStatus.loading => const _LoadingState(),
            RoomsLoadStatus.error => _ErrorState(
              onRetry: widget.repository.loadRooms,
            ),
            RoomsLoadStatus.loaded => _buildLoadedContent(),
          };
        },
      ),
    );
  }

  Widget _buildLoadedContent() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final searched = widget.repository.searchRooms(_searchController.text);
    final exactCode = roomInviteId(_searchController.text);
    final yours = _section == _RoomSection.yours;
    final rooms = !yours
        ? searched
              .where(
                (room) =>
                    !_isJoinedOrOwned(room) &&
                    (!widget.repository.supportsDiscovery ||
                        widget.repository.isDiscoverable(room.roomId)),
              )
              .toList()
        : searched
              .where(
                (room) => switch (_filter) {
                  _RoomFilter.all => _isJoinedOrOwned(room),
                  _RoomFilter.owned => room.ownerId == widget.currentUserId,
                  _RoomFilter.invitations =>
                    !_isJoinedOrOwned(room) &&
                        widget.repository.hasInvitationIndex(room.roomId),
                },
              )
              .toList();
    final unavailable = yours && _filter == _RoomFilter.invitations
        ? widget.repository.unavailableInvitationCodes.toList()
        : const <String>[];
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: AppSegmentedTabs<_RoomSection>(
              options: const {
                _RoomSection.yours: 'Của bạn',
                _RoomSection.discover: 'Khám phá',
              },
              selected: _section,
              onChanged: (section) => setState(() => _section = section),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Tìm theo tên, lĩnh vực hoặc mã phòng',
                prefixIcon: const Icon(
                  PhosphorIconsRegular.magnifyingGlass,
                  size: 19,
                ),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa từ khóa',
                        icon: const Icon(PhosphorIconsRegular.x, size: 17),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      ),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) {
                if (exactCode != null &&
                    widget.loadFriendUids != null &&
                    !searched.any((room) => room.roomId == exactCode)) {
                  Navigator.of(context)
                      .pushNamed('/join-room', arguments: exactCode);
                }
              },
            ),
          ),
          if (exactCode != null &&
              widget.loadFriendUids != null &&
              !searched.any((room) => room.roomId == exactCode))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
              child: AppGroupedCard(
                dividerIndent: 0,
                children: [
                  ListTile(
                    leading: const AppIconBadge(
                      icon: PhosphorIconsRegular.link,
                      size: 36,
                      iconSize: 18,
                    ),
                    title: const Text('Mở lời mời theo mã phòng'),
                    trailing: const Icon(
                      PhosphorIconsRegular.caretRight,
                      size: 16,
                    ),
                    onTap: () =>
                        Navigator.of(context)
                            .pushNamed('/join-room', arguments: exactCode),
                  ),
                ],
              ),
            ),
          if (yours)
            SectionFilters(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              options: const {
                _RoomFilter.all: 'Tất cả',
                _RoomFilter.owned: 'Của tôi',
                _RoomFilter.invitations: 'Lời mời',
              },
              selected: _filter,
              onChanged: (filter) => setState(() => _filter = filter),
            ),
          Expanded(
            child: rooms.isEmpty && unavailable.isEmpty
                ? ListView(
                    padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
                    children: [
                      Center(
                        child: AppIconBadge(
                          icon: _searchController.text.isNotEmpty
                              ? PhosphorIconsRegular.magnifyingGlass
                              : yours && _filter == _RoomFilter.invitations
                              ? PhosphorIconsRegular.envelopeSimple
                              : PhosphorIconsRegular.usersThree,
                          size: 52,
                          iconSize: 24,
                          radius: 14,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _searchController.text.isNotEmpty
                            ? 'Không tìm thấy phòng phù hợp'
                            : yours
                            ? _filter == _RoomFilter.invitations
                                  ? 'Chưa có lời mời.'
                                  : 'Chưa có phòng'
                            : 'Chưa có phòng nào khả dụng. Bạn có thể tham gia bằng mã phòng.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Center(
                        child: TextButton(
                          onPressed: yours ? _openCreateRoom : _requestByCode,
                          child: Text(yours ? 'Tạo phòng' : 'Nhập mã phòng'),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      for (final code in unavailable)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AppGroupedCard(
                            dividerIndent: 0,
                            children: [
                              ListTile(
                                title: const Text(
                                  'Lời mời phòng chưa khả dụng',
                                ),
                                subtitle: Text(code),
                                trailing: TextButton(
                                  onPressed: () async {
                                    try {
                                      await widget.repository
                                          .declineRoomInvitation(
                                            code,
                                            currentUserId: widget.currentUserId,
                                          );
                                    } catch (_) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Không thể cập nhật lời mời. Vui lòng thử lại.',
                                                ),
                                              ),
                                            );
                                      }
                                    }
                                  },
                                  child: const Text('Từ chối lời mời'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final room in rooms) _roomTile(room),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _roomTile(StudyRoom room) {
    final member = widget.repository.memberOf(
      room.roomId,
      widget.currentUserId,
    );
    final status =
        member?.role == RoomRole.owner || room.ownerId == widget.currentUserId
        ? 'Chủ phòng'
        : member != null
        ? 'Đã tham gia'
        : widget.repository.invitationOf(room.roomId, widget.currentUserId) !=
              null
        ? 'Có lời mời'
        : widget.repository.hasJoinRequest(room.roomId, widget.currentUserId)
        ? 'Chờ duyệt'
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: StudyRoomCard(
        room: room,
        repository: widget.repository,
        currentUserId: widget.currentUserId,
        onOpenOverview: () => _openRoom(room),
        onOpenDiscussion: widget.onOpenDiscussion,
        status: status,
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            'Đang tải danh sách phòng...',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: studyCommunityCardDecoration(theme),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIconBadge(
                icon: PhosphorIconsRegular.cloudSlash,
                size: 52,
                iconSize: 24,
                radius: 14,
                backgroundColor: colors.errorContainer.withValues(alpha: 0.45),
                foregroundColor: colors.error,
              ),
              const SizedBox(height: 14),
              Text(
                'Không thể tải danh sách phòng.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Kiểm tra kết nối và thử lại.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(
                  PhosphorIconsRegular.arrowsClockwise,
                  size: 18,
                ),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
