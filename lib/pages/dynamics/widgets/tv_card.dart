import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/models/dynamics/result.dart';
import 'package:PiliPlus/pages/dynamics_repost/view.dart';
import 'package:PiliPlus/pages/tv/card.dart';
import 'package:PiliPlus/utils/date_utils.dart';
import 'package:PiliPlus/utils/num_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

enum _Action { detail, author, like, repost, unfold, more }

class TvDynamicCard extends StatefulWidget {
  const TvDynamicCard({
    super.key,
    required this.item,
    required this.onMore,
    this.onUnfold,
  });

  final DynamicItemModel item;
  final ValueChanged<BuildContext> onMore;
  final VoidCallback? onUnfold;

  @override
  State<TvDynamicCard> createState() => _TvDynamicCardState();
}

class _TvDynamicCardState extends State<TvDynamicCard> {
  DynamicItemModel get item => widget.item;

  Future<void> _menu() async {
    final stat = item.modules.moduleStat;
    final action = await showDialog<_Action>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('动态操作'),
        children: [
          for (final (action, label) in [
            (_Action.detail, '查看详情与评论'),
            if (item.modules.moduleAuthor?.mid != null)
              (_Action.author, 'UP 主空间'),
            if (stat?.like != null)
              (_Action.like, stat!.like!.status == true ? '取消点赞' : '点赞'),
            if (stat?.forward != null) (_Action.repost, '转发'),
            if (item.modules.moduleFold != null && widget.onUnfold != null)
              (_Action.unfold, '展开折叠动态'),
            (_Action.more, '更多操作'),
          ])
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              onPressed: () => Navigator.pop(context, action),
              child: Text(label),
            ),
        ],
      ),
    );
    if (!mounted) return;
    switch (action) {
      case _Action.detail:
        PageUtils.pushDynDetail(item, isPush: true, viewComment: true);
      case _Action.author:
        Get.toNamed('/member?mid=${item.modules.moduleAuthor!.mid}');
      case _Action.like:
        RequestUtils.onLikeDynamic(item, stat!.like!.status == true, () {
          if (mounted) setState(() {});
        });
      case _Action.repost:
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => RepostPanel(
            item: item,
            onSuccess: () {
              stat!.forward!.count = (stat.forward!.count ?? 0) + 1;
              if (mounted) setState(() {});
            },
            replyInfo: item.basic?.replyInfo,
            mentionItem: item.modules.moduleAuthor?.mentionItem,
          ),
        );
      case _Action.unfold:
        widget.onUnfold?.call();
      case _Action.more:
        widget.onMore(context);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.of(context);
    final author = item.modules.moduleAuthor;
    final content = item.modules.moduleDynamic;
    // Preview the original of a repost, but open the forwarding post itself.
    final preview = item.type == 'DYNAMIC_TYPE_FORWARD' && item.orig != null
        ? item.orig!
        : item;
    final major = preview.modules.moduleDynamic?.major;
    final video =
        major?.archive ?? major?.ugcSeason ?? major?.pgc ?? major?.courses;
    final opus = major?.opus;
    final picture = opus?.pics?.firstOrNull;
    final cover =
        video?.cover ??
        major?.liveRcmd?.cover ??
        major?.live?.cover ??
        major?.subscriptionNew?.liveRcmd?.content?.livePlayInfo?.cover ??
        picture?.src ??
        picture?.url ??
        major?.common?.cover ??
        major?.medialist?.cover;
    final title =
        video?.title ??
        major?.liveRcmd?.title ??
        major?.live?.title ??
        major?.subscriptionNew?.liveRcmd?.content?.livePlayInfo?.title ??
        opus?.title ??
        major?.common?.title ??
        major?.medialist?.title;
    final text =
        content?.desc?.text ??
        opus?.summary?.text ??
        preview.modules.moduleDynamic?.desc?.text ??
        major?.none?.tips ??
        '查看动态';
    final label = switch (item.type) {
      'DYNAMIC_TYPE_FORWARD' => '转发',
      'DYNAMIC_TYPE_AV' || 'DYNAMIC_TYPE_UGC_SEASON' => '视频',
      'DYNAMIC_TYPE_LIVE' ||
      'DYNAMIC_TYPE_LIVE_RCMD' ||
      'DYNAMIC_TYPE_SUBSCRIPTION_NEW' => '直播',
      'DYNAMIC_TYPE_ARTICLE' => '专栏',
      _ => '动态',
    };
    final stat = item.modules.moduleStat;
    final time = author?.pubTs != null
        ? DateFormatUtils.dateFormat(author!.pubTs)
        : author?.pubTime;
    final displayTitle = title?.isNotEmpty == true ? title! : text;

    return TvCard(
      onActivate: () => PageUtils.pushDynDetail(item),
      onMenu: _menu,
      child: Material(
        color: colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: .6)),
        ),
        child: InkWell(
          onTap: () => PageUtils.pushDynDetail(item),
          onLongPress: _menu,
          onSecondaryTap: _menu,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (cover?.isNotEmpty == true)
                      NetworkImgLayer.adaptive(
                        src: cover,
                        quality: 40,
                        borderRadius: BorderRadius.zero,
                      )
                    else
                      ColoredBox(
                        color: colors.secondaryContainer.withValues(alpha: .35),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 34, 14, 10),
                          child: Text(
                            text,
                            maxLines: 6,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, height: 1.4),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 8,
                      left: 10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface.withValues(alpha: .9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            label,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                    if (video?.durationText case final duration?)
                      Positioned(
                        bottom: 8,
                        right: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            child: Text(
                              duration,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            author?.name ?? '动态',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (time != null)
                          Flexible(
                            child: Text(
                              time,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: colors.outline,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    DefaultTextStyle.merge(
                      style: TextStyle(fontSize: 11, color: colors.outline),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${NumUtils.numFormat(stat?.comment?.count ?? 0)} 评论 · ${NumUtils.numFormat(stat?.like?.count ?? 0)} 赞',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Text('菜单 · 更多'),
                        ],
                      ),
                    ),
                    if (item.modules.moduleFold != null)
                      Text(
                        '含折叠动态 · 菜单展开',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: colors.primary),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
