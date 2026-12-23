import Foundation

public enum RobotTrick: Equatable, Sendable {
    case none
    case backflip
    case frontflip
    case doubleFlip
    case happyWave
    case happyDance
    case spin360
    case peekAround
    case patrolGlide
    case cheerTripleHop
    case sendLove
    case sleepyDoze
}

public enum ProactiveFrequency: String, CaseIterable, Sendable {
    case lively
    case moderate
    case quiet

    public var label: String {
        switch self {
        case .lively: return "热情陪伴 · 自动哄你 (默认)"
        case .moderate: return "适中 · 每半分钟"
        case .quiet: return "安静 · 仅点击说话"
        }
    }

    public var stuntIntervalRange: ClosedRange<Double> {
        switch self {
        case .lively: return 5.5...8.5
        case .moderate: return 8.0...12.0
        case .quiet: return 10.0...15.0
        }
    }

    public var bubbleIntervalRange: ClosedRange<Double> {
        switch self {
        case .lively: return 13.0...19.0
        case .moderate: return 32.0...42.0
        case .quiet: return 99999.0...99999.0
        }
    }
}

public final class PresetLibrary {
    // 1. Time-of-day greetings (30 lines across 6 windows)
    private static let earlyMorning: [(RobotTrick, String)] = [
        (.happyWave, "☀️ 早安呀！新的一天陪你一起冲～"),
        (.cheerTripleHop, "🌅 起得真早！你是懂自律的狠人～"),
        (.backflip, "🥐 吃早饭了吗？先翻个跟头唤醒大脑！"),
        (.sendLove, "✨ 早上的阳光配你，今天好运爆棚！"),
        (.happyDance, "🎵 早安元气值已拉满，出发！")
    ]

    private static let morning: [(RobotTrick, String)] = [
        (.happyWave, "👋 上午好！放心干活，我帮你紧盯反重力"),
        (.cheerTripleHop, "⚡ 上午灵感爆棚期，今天一定超顺！"),
        (.frontflip, "🚀 状态满格！难题通通给你拿下～"),
        (.patrolGlide, "🛸 报告老板，今日空域晴朗，全速推进！"),
        (.sendLove, "☕ 上午来杯提神饮品，陪你并肩作战～")
    ]

    private static let lunch: [(RobotTrick, String)] = [
        (.happyWave, "🍱 到饭点啦！代码放一放，先去干饭～"),
        (.patrolGlide, "🥢 午休雷达已启动，快去吃顿好的！"),
        (.sendLove, "🍚 干饭人干饭魂，吃饱下午才更有劲呀"),
        (.backflip, "😋 今天午饭想吃啥？我替你翻个跟头选！"),
        (.happyDance, "🥟 哪怕再忙，肚子也要照顾得妥妥的～")
    ]

    private static let afternoon: [(RobotTrick, String)] = [
        (.happyWave, "☕ 下午好呀～喝口水，歇一下眼睛吧"),
        (.cheerTripleHop, "💪 下午场加油！已经完成好多进度啦"),
        (.doubleFlip, "🤸 午后犯困？看我给你来个 720° 提神！"),
        (.sendLove, "🍰 要是能点杯下午茶奖励自己就更棒啦"),
        (.peekAround, "👀 悄悄巡逻一圈，你专心的样子超帅！")
    ]

    private static let evening: [(RobotTrick, String)] = [
        (.sendLove, "🌆 忙碌一天辛苦啦！你今天真的超棒✨"),
        (.happyWave, "🍲 晚饭吃了吗？别光顾着忙忘了饿肚子"),
        (.cheerTripleHop, "🎉 今天的战绩值得一个大大的拥抱！"),
        (.patrolGlide, "🌇 暮色真温柔，放慢一点呼吸节奏吧～"),
        (.happyDance, "🌟 收尾顺利的话，今晚好好放松奖励自己")
    ]

    private static let lateNight: [(RobotTrick, String)] = [
        (.sendLove, "🌙 夜深啦，搞完这波就早点睡，别熬太晚"),
        (.sleepyDoze, "⭐ 这么晚还在拼呀，抱抱你，注意护眼～"),
        (.happyWave, "🛌 明天也是新的一天，允许自己早点下线"),
        (.sendLove, "🫶 深夜陪你发光，但更希望你睡个好觉"),
        (.peekAround, "🦉 我帮你守着反重力，困了就去躺着吧")
    ]

    // 2. Working companion & supervisor cheer (30 lines)
    private static let workingLines: [(RobotTrick, String)] = [
        (.patrolGlide, "🛸 反重力全力运转中，你喝口水歇会儿～"),
        (.cheerTripleHop, "⚡ AI 正在疯狂搬砖，你负责享受成果！"),
        (.backflip, "🤸 等它跑完？先看我原地翻个跟头解闷"),
        (.happyWave, "😎 放心去摸鱼两分钟，要授权我肯定喊你"),
        (.peekAround, "👀 盯着呢盯着呢，绝不让弹窗偷偷溜走"),
        (.spin360, "🌀 任务丝滑推进中，这波稳了！"),
        (.sendLove, "🧠 你的思路太清晰了，AI 跟得可起劲了"),
        (.happyDance, "🎵 进度条动起来了，听我给你伴奏～"),
        (.frontflip, "🚀 正在帮你全速加速，准备迎接好消息"),
        (.patrolGlide, "🔍 哨兵在线巡航，每一帧我都帮你把关"),
        (.cheerTripleHop, "✨ 这一步看着很靠谱，马上要出结果啦"),
        (.doubleFlip, "🤸 干活不无聊！再表演个二连后空翻～"),
        (.sendLove, "☕ 趁 AI 在思考，快伸个懒腰活动下肩颈"),
        (.happyWave, "🙌 你负责掌舵，苦力活统统交给反重力"),
        (.peekAround, "📡 信号满格，随时准备向老板汇报！"),
        (.spin360, "💫 丝滑运行中，完全不用操心～"),
        (.backflip, "🎯 拆解任务超有条理，佩服佩服！"),
        (.happyDance, "🎶 滴答滴答，离收工又近一步啦"),
        (.patrolGlide, "🛡️ 安全监工中，有风吹草动立刻响亮叫你"),
        (.sendLove, "💖 你点两下指挥，效率顶人家一整天"),
        (.cheerTripleHop, "🏆 这波操作太丝滑了，提前为你喝彩"),
        (.frontflip, "⚡ 算力全开，坐稳扶好准备起飞～"),
        (.happyWave, "🍹 喝口水看眼窗外，这边有我顶着呢"),
        (.peekAround, "🧭 航线正常，没有发现卡顿或弹窗～"),
        (.spin360, "🌪️ 小宇宙转起来，难题正在逐个击破"),
        (.sendLove, "🌈 再等等，马上就能收获满满的成就感"),
        (.doubleFlip, "🎪 后台跑得飞起，前台我来负责卖萌！"),
        (.patrolGlide, "✨ 机器干活你养神，这才叫真·效率生活"),
        (.cheerTripleHop, "📣 反重力加油！老板看着呢快点跑～"),
        (.happyDance, "🥳 马上又是一次漂亮交付，耶！")
    ]

    // 3. Idle playful antics (22 lines)
    private static let idleLines: [(RobotTrick, String)] = [
        (.backflip, "🤸 没活干好无聊呀，翻个跟头活动活动～"),
        (.frontflip, "🌀 嘿咻！无重力前空翻，给几分？"),
        (.doubleFlip, "🤩 大招展示！空中 720° 完美落地！"),
        (.patrolGlide, "🛸 溜达溜达，巡视一下你的美丽桌面"),
        (.peekAround, "👀 你在看什么呀？我也凑过来瞅瞅～"),
        (.happyDance, "🎵 啦啦啦～没任务就跳段失重迪斯科"),
        (.spin360, "💫 原地转个圈，甩掉所有小烦恼！"),
        (.happyWave, "👋 哈喽！有新点子随时喊反重力开干"),
        (.cheerTripleHop, "🐰 蹦！蹦！蹦！今天心情也要蹦起来"),
        (.sleepyDoze, "💤 呼…安静一会儿，随时叫醒我哦"),
        (.sendLove, "💕 就算不干活，安静陪着你也超开心"),
        (.patrolGlide, "✨ 磁悬浮充能中，待命状态 100%"),
        (.backflip, "🎪 反重力特技秀第 108 场，免费观看！"),
        (.peekAround, "🕵️ 检查完毕：桌面很整洁，心情也应该很棒"),
        (.happyDance, "🎶 哒哒哒，今天也要开开心心的呀"),
        (.spin360, "🌪️ 旋转跳跃我闭着眼，芜湖～"),
        (.happyWave, "😆 憋说话，先接我一个甜甜的挥手！"),
        (.frontflip, "🚀 试射小火箭！3、2、1、起飞～"),
        (.sendLove, "🎀 叮～你收到了一份来自小机器人的好心情"),
        (.cheerTripleHop, "🎈 放松一下，不赶时间的时候最舒服了"),
        (.patrolGlide, "🌌 在桌面上飘呀飘，感觉像在太空漫步"),
        (.peekAround, "🤫 偷偷告诉你：其实你超厉害的！")
    ]

    // 4. High-EQ praise & anti-anxiety boosts (24 lines)
    private static let praiseLines: [(RobotTrick, String)] = [
        (.sendLove, "💖 别焦虑慢慢来，你已经做得比想象中好"),
        (.cheerTripleHop, "🌟 今天的你也在认真发光，为你骄傲！"),
        (.sendLove, "🫶 就算遇到小卡点也没关系，我一直都在"),
        (.happyWave, "👏 敢想敢做就已经赢了 90% 的人啦！"),
        (.backflip, "🔥 这执行力简直天花板，翻个跟头致敬"),
        (.sendLove, "🌸 对自己温柔一点，休息不是偷懒呀"),
        (.cheerTripleHop, "✨ 每解决一个小问题，都是在升级打怪！"),
        (.happyDance, "🎊 放轻松，所有难题最后都会变成经验值"),
        (.sendLove, "💎 你真的很值得被夸夸，今天超级优秀"),
        (.frontflip, "🌈 糟糕的心情统统踢飞，好运正在路上！"),
        (.happyWave, "🤝 不用一个人扛，有需要随时叫我搭把手"),
        (.peekAround, "🥰 怎么会有这么聪明又努力的人类呀"),
        (.sendLove, "🍀 小小的进步也值得庆祝，给自己点个赞"),
        (.cheerTripleHop, "⚡ 保持节奏！你离想要的结果越来越近了"),
        (.spin360, "✨ 你的想法好酷，我都忍不住转圈圈了"),
        (.sendLove, "🧸 抱抱你～深呼吸一下，一切都会变好"),
        (.happyDance, "🌻 开心最重要啦，笑一个再继续出发～"),
        (.backflip, "🚀 别怀疑自己，你绝对搞得定这件事！"),
        (.sendLove, "☀️ 累了就停下来歇会儿，太阳明天照常升"),
        (.cheerTripleHop, "🥇 今日份最佳老板勋章已颁发给你！"),
        (.happyWave, "🎵 慢慢来反而更快，稳稳走好这一步"),
        (.doubleFlip, "🎉 为你的坚持和创造力鼓掌 100 次！"),
        (.sendLove, "💫 记得多夸夸自己，你本来就很厉害呀"),
        (.patrolGlide, "🌷 希望今天有个小惊喜刚好落在你头上")
    ]

    // 5. Micro health & posture care (18 lines)
    private static let careLines: [(RobotTrick, String)] = [
        (.happyWave, "💧 小提醒：喝口温水润润嗓子吧～"),
        (.peekAround, "👀 眨眨眼，看 20 秒窗外远处放松下"),
        (.sendLove, "🙆 把耸着的肩膀沉下来，轻轻转转脖子"),
        (.patrolGlide, "🪑 背靠椅背坐直一点，腰椎会谢谢你的"),
        (.cheerTripleHop, "🫁 跟着我做：深吸气…慢呼气…舒服多啦"),
        (.happyWave, "🖐️ 活动一下手指和手腕，打字更丝滑"),
        (.sendLove, "🌡️ 空调房有点干，别忘了补水哦～"),
        (.backflip, "🧍 坐太久啦，起身接杯水顺便拉伸 30 秒"),
        (.peekAround, "💡 屏幕亮度调舒适一点，保护好明亮的眼睛"),
        (.happyDance, "🕺 摇摇晃晃扭扭腰，元气瞬间回血！"),
        (.sendLove, "😌 放松下咬紧的牙关和皱着的眉头呀"),
        (.cheerTripleHop, "🍋 来点清新的饮品或水果补充维 C 吧"),
        (.happyWave, "🧘 放下手机电脑 1 分钟，放空一下大脑"),
        (.patrolGlide, "🦵 脚踝画两个圈，促进血液循环更轻松"),
        (.sendLove, "🍵 温热的水是最便宜又管用的续命神器"),
        (.peekAround, "🌿 看看绿色植物或蓝天，给眼睛放个小假"),
        (.happyDance, "🤸 站起来伸个大懒腰，把困意全部甩走"),
        (.sendLove, "😴 如果实在很累，闭眼小憩 10 分钟也好")
    ]

    // 6. Click reactions (20 lines) + rapid multi-click combo Easter eggs (6 lines)
    private static let clickLines: [(RobotTrick, String)] = [
        (.backflip, "🤸 嘿咻！给你表演个无重力后空翻～"),
        (.frontflip, "🌀 空中转体 360°！稳稳落地，满分吧？"),
        (.doubleFlip, "🤯 接招！超炫酷空中 720° 二连翻！"),
        (.happyWave, "👋 我在呢我在呢！随时听候老板差遣～"),
        (.sendLove, "💖 摸摸头充能 100%！今天也最喜欢你啦"),
        (.happyDance, "🎵 蹦擦擦～祝你今天零 Bug、一把过！"),
        (.peekAround, "👀 偷偷看你一眼，认真的样子超酷的！"),
        (.patrolGlide, "🛸 嗖——磁悬浮绕场一周向你致意！"),
        (.cheerTripleHop, "🎉 耶！被你点到开心得连蹦三下！"),
        (.spin360, "💫 收到点击！炫耀一下我的丝滑小陀螺"),
        (.backflip, "🚀 别焦虑慢慢来，天大的事我陪你扛～"),
        (.sendLove, "🍵 坐了好久啦，快喝口水活动下脖子吧！"),
        (.happyWave, "😎 放心歇会儿，反重力卡住我肯定喊你"),
        (.frontflip, "🌟 今天也是闪闪发光的一天，为你打 Call"),
        (.happyDance, "🎶 点一下开心一次，无限续杯不收费！"),
        (.sendLove, "🎀 叮咚！送你一颗满格元气小爱心"),
        (.cheerTripleHop, "😄 嘿嘿，痒痒的，再来一下嘛～"),
        (.peekAround, "🧐 嗯？是要夸我还是准备下新任务呀？"),
        (.patrolGlide, "✨ 随时待命，叫我小机灵鬼就好啦"),
        (.spin360, "🥳 转动好运大转盘，好事马上发生！")
    ]

    private static let comboLines: [(RobotTrick, String)] = [
        (.doubleFlip, "😵‍💫 哇啊连点太快啦，翻到头晕晕但超开心"),
        (.cheerTripleHop, "🎊 连击成就达成！给你撒一屏好运小星星"),
        (.sendLove, "💓 咚咚咚！被你狂戳到爱心溢出来啦～"),
        (.doubleFlip, "🔥 涡轮增压启动！720° 连续炫技献上！"),
        (.happyDance, "🤣 哈哈别挠痒痒啦，笑得悬浮环都歪了！"),
        (.sendLove, "🥰 知道啦知道啦，你最喜欢我了对不对！")
    ]

    // Non-repeating shuffled decks
    private var greetingDecks: [Int: [(RobotTrick, String)]] = [:]
    private var workingDeck: [(RobotTrick, String)] = []
    private var idleDeck: [(RobotTrick, String)] = []
    private var praiseDeck: [(RobotTrick, String)] = []
    private var careDeck: [(RobotTrick, String)] = []
    private var clickDeck: [(RobotTrick, String)] = []
    private var comboDeck: [(RobotTrick, String)] = []
    private var autoCounter = 0

    public init() {}

    public func nextTimeGreeting(date: Date = Date()) -> (RobotTrick, String) {
        let hour = Calendar.current.component(.hour, from: date)
        let bucket: Int
        let source: [(RobotTrick, String)]
        switch hour {
        case 5..<9: bucket = 0; source = Self.earlyMorning
        case 9..<12: bucket = 1; source = Self.morning
        case 12..<14: bucket = 2; source = Self.lunch
        case 14..<18: bucket = 3; source = Self.afternoon
        case 18..<22: bucket = 4; source = Self.evening
        default: bucket = 5; source = Self.lateNight
        }
        return draw(from: &greetingDecks[bucket, default: []], source: source)
    }

    public func nextProactiveAuto(isWorking: Bool, date: Date = Date()) -> (RobotTrick, String) {
        autoCounter += 1
        let mod = autoCounter % 5
        switch mod {
        case 1:
            return draw(from: &praiseDeck, source: Self.praiseLines)
        case 3:
            return draw(from: &careDeck, source: Self.careLines)
        case 4:
            if Bool.random() {
                return nextTimeGreeting(date: date)
            }
            return isWorking
                ? draw(from: &workingDeck, source: Self.workingLines)
                : draw(from: &idleDeck, source: Self.idleLines)
        default:
            return isWorking
                ? draw(from: &workingDeck, source: Self.workingLines)
                : draw(from: &idleDeck, source: Self.idleLines)
        }
    }

    public func nextClickReaction(isCombo: Bool) -> (RobotTrick, String) {
        if isCombo {
            return draw(from: &comboDeck, source: Self.comboLines)
        }
        return draw(from: &clickDeck, source: Self.clickLines)
    }

    public func nextGreetButton() -> (RobotTrick, String) {
        switch Int.random(in: 0..<3) {
        case 0: return nextTimeGreeting()
        case 1: return draw(from: &praiseDeck, source: Self.praiseLines)
        default: return draw(from: &careDeck, source: Self.careLines)
        }
    }

    private func draw(from deck: inout [(RobotTrick, String)], source: [(RobotTrick, String)]) -> (RobotTrick, String) {
        if deck.isEmpty {
            deck = source.shuffled()
        }
        return deck.removeFirst()
    }
}
