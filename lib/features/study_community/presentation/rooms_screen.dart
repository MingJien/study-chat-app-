import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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
              final code = controller.text.trim();
              final pending = widget.repository.hasJoinRequest(
                code,
                widget.currentUserId,
              );
              return AlertDialog(
                title: const Text('Gửi yêu cầu bằng mã phòng'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: controller,
                      autocorrect: false,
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
                      ),
                    ),
                    if (pending)
                      const Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Text('Chờ duyệt'),
                      ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Hủy'),
                  ),
                  if (widget.repository.hasInvitationIndex(code))
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              busy = true;
                              setDialogState(() {});
                              try {
                                await widget.repository.declineRoomInvitation(
                                  code,
                                  currentUserId: widget.currentUserId,
                                );
                              } catch (_) {
                                if (dialogContext.mounted) {
                                  ScaffoldMessenger.of(dialogContext)
                                      .showSnackBar(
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
                      onPressed: busy
                          ? null
                          : () async {
                              busy = true;
                              setDialogState(() {});
                              try {
                                await widget.repository.cancelJoinRequest(
                                  code,
                                  currentUserId: widget.currentUserId,
                                );
                                if (dialogContext.mounted) {
                                  setDialogState(() {});
                                }
                              } catch (_) {
                                if (dialogContext.mounted) {
                                  ScaffoldMessenger.of(dialogContext)
                                      .showSnackBar(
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
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            busy = true;
                            setDialogState(() {});
                            try {
                              await widget.repository.refreshCodeRequestStatus(
                                code,
                                currentUserId: widget.currentUserId,
                              );
                              trackedCode = code;
                            } catch (_) {
                              if (dialogContext.mounted) {
                                ScaffoldMessenger.of(dialogContext)
                                    .showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Không thể kiểm tra yêu cầu. Vui lòng thử lại.',
                                        ),
                                      ),
                                    );
                              }
                            } finally {
                              busy = false;
                              if (dialogContext.mounted) setDialogState(() {});
                            }
                          },
                    child: const Text('Kiểm tra'),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            if (busy) return;
                            busy = true;
                            setDialogState(() {});
                            try {
                              await widget.repository.requestRoomByCode(
                                code,
                                currentUserId: widget.currentUserId,
                              );
                              if (!dialogContext.mounted || !mounted) return;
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
                                ScaffoldMessenger.of(dialogContext)
                                    .showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Không thể gửi yêu cầu. Vui lòng kiểm tra mã và thử lại.',
                                        ),
                                      ),
                                    );
                              }
                            } finally {
                              busy = false;
                              if (dialogContext.mounted) setDialogState(() {});
                            }
                          },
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
    final searched = widget.repository.searchRooms(_searchController.text);
    final exactCode = roomInviteId(_searchController.text);
    final yours = _section == _RoomSection.yours;
    final rooms = !yours
        ? searched.where((room) => !_isJoinedOrOwned(room)).toList()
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
          SectionFilters(
            options: const {
              _RoomSection.yours: 'Của bạn',
              _RoomSection.discover: 'Khám phá',
            },
            selected: _section,
            onChanged: (section) => setState(() => _section = section),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Tìm theo tên, môn học hoặc mã phòng',
                prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xóa từ khóa',
                        icon: const Icon(PhosphorIconsRegular.x),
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
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Mở lời mời theo mã phòng'),
              onTap: () =>
                  Navigator.of(context)
                      .pushNamed('/join-room', arguments: exactCode),
            ),
          if (yours)
            SectionFilters(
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
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(
                        _searchController.text.isNotEmpty
                            ? 'Không tìm thấy phòng phù hợp'
                            : yours
                            ? _filter == _RoomFilter.invitations
                                  ? 'Chưa có lời mời.'
                                  : 'Chưa có phòng học'
                            : 'Chưa có phòng nào khả dụng. Bạn có thể tham gia bằng mã phòng.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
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
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                    children: [
                      for (final code in unavailable)
                        ListTile(
                          title: const Text('Lời mời phòng chưa khả dụng'),
                          subtitle: Text(code),
                          trailing: TextButton(
                            onPressed: () async {
                              try {
                                await widget.repository.declineRoomInvitation(
                                  code,
                                  currentUserId: widget.currentUserId,
                                );
                              } catch (_) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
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
      padding: const EdgeInsets.only(bottom: 12),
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
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Đang tải danh sách phòng...'),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: studyCommunityCardDecoration(theme),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                PhosphorIconsRegular.cloudSlash,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: 16),
              const Text(
                'Không thể tải danh sách phòng.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Kiểm tra kết nối và thử lại.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(PhosphorIconsRegular.arrowsClockwise),
                label: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
