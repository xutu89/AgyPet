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
    // Extended interactive click animations
    case rocketLaunch
    case figureEight
    case jellySquish
    case dizzyWobble
    case bowSalute
    case tornadoSpin
    case shyPeek
    case confettiBurst
}

public enum ProactiveFrequency: String, CaseIterable, Sendable {
    case lively
    case moderate
    case quiet

    public var label: String {
        switch self {
        case .lively: return "轻量搭子 · 约 5 分钟 (默认)"
        case .moderate: return "沉稳僚机 · 约 10 分钟"
        case .quiet: return "静默值守 · 仅点击回应"
        }
    }

    public var stuntIntervalRange: ClosedRange<Double> {
        switch self {
        case .lively: return 280.0...320.0
        case .moderate: return 540.0...660.0
        case .quiet: return 99999.0...99999.0
        }
    }

    public var bubbleIntervalRange: ClosedRange<Double> {
        switch self {
        case .lively: return 300.0...360.0
        case .moderate: return 600.0...720.0
        case .quiet: return 99999.0...99999.0
        }
    }
}

public final class PresetLibrary {
    // 1. Time-of-day greetings (30 lines across 6 windows)
    private static let earlyMorning: [(RobotTrick, String)] = [
        (.happyWave, "☀️ 早，比 cron 任务还准时。黑咖啡备好没"),
        (.cheerTripleHop, "🌅 这点上线，纯纯硬核自律选手"),
        (.backflip, "🥐 先垫口早饭再看日志，胃比报错金贵"),
        (.sendLove, "⚡ 早盘头脑最清醒，今天硬骨头稳了"),
        (.happyDance, "☕ 晨间环境自检 200 OK，开干")
    ]

    private static let morning: [(RobotTrick, String)] = [
        (.happyWave, "🫡 上午好，架构你把关，哨兵我盯着"),
        (.cheerTripleHop, "⚡ 上午深度思考黄金期，少开会多推进"),
        (.frontflip, "🚀 状态在线，今天这波交付稳得很"),
        (.patrolGlide, "🛸 后台空域晴朗，没有漏掉任何授权弹窗"),
        (.sendLove, "☕ 上午先来杯美式，把思路拉到满帧")
    ]

    private static let lunch: [(RobotTrick, String)] = [
        (.happyWave, "🍱 到点了，放下终端先去整顿热乎饭"),
        (.patrolGlide, "🥢 猪脚饭还是热汤面？别拿咖啡顶午饭"),
        (.sendLove, "🍚 胃里踏实，下午排查 Bug 才有底气"),
        (.backflip, "😋 代码不会跑路，但热饭凉了真不好吃"),
        (.happyDance, "🥟 午休一小时，比死磕两小时更出活")
    ]

    private static let afternoon: [(RobotTrick, String)] = [
        (.happyWave, "☕ 下午犯困正常，来杯冰美式或浓茶醒醒"),
        (.cheerTripleHop, "💪 半场进度稳步推进，稳住节奏就行"),
        (.doubleFlip, "🤸 午后掉帧？看我 720° 空翻帮你提神"),
        (.sendLove, "🍵 眼睛离开屏幕两分钟，喝口温水续个命"),
        (.peekAround, "👀 巡航正常，下午场照样丝滑拿下")
    ]

    private static let evening: [(RobotTrick, String)] = [
        (.sendLove, "🌆 今天战绩不错，该收尾就果断收尾"),
        (.happyWave, "🍲 晚饭吃实在点，工作永远干不完"),
        (.cheerTripleHop, "🍺 忙完这一轮，下班给自己留点生活空间"),
        (.patrolGlide, "🌇 暮色下来了，节奏切回巡航档吧"),
        (.happyDance, "🌟 今天的 commit 很漂亮，晚上好好松弛")
    ]

    private static let lateNight: [(RobotTrick, String)] = [
        (.sendLove, "🌙 太晚了老哥，合上盖子保睡眠保发际线"),
        (.sleepyDoze, "⭐ 这点还在死磕？明早清醒十分钟顶一小时"),
        (.happyWave, "🛌 睡眠是最好的 GC，该清理下大脑内存了"),
        (.sendLove, "🦉 后台我先守着，没急事真别熬夜硬顶"),
        (.peekAround, "🔋 电量见底就充电，明天照样能打硬仗")
    ]

    // 2. Working companion & supervisor cheer (30 lines)
    private static let workingLines: [(RobotTrick, String)] = [
        (.patrolGlide, "🛸 硅基小弟正在搬砖，架构师请先喝口茶"),
        (.cheerTripleHop, "⚡ AI 在疯狂输出，你负责审思路控方向"),
        (.backflip, "🤸 等它跑构建？看我原地翻个跟头解个闷"),
        (.happyWave, "😎 放心去倒杯水，要授权我立刻亮灯喊你"),
        (.peekAround, "👀 stdout 和弹窗我盯着，漏不掉半个请求"),
        (.spin360, "🌀 任务丝滑推进，没见死锁也没卡住"),
        (.sendLove, "🧠 你的需求拆得够细，AI 跑起来贼顺"),
        (.happyDance, "🎵 二十岁熬夜敲代码，三十岁指挥舰队"),
        (.frontflip, "🚀 算力全开，坐稳等它吐结果就行"),
        (.patrolGlide, "🔍 哨兵在线巡检，有异常第一时间叫你"),
        (.cheerTripleHop, "✨ 这一步逻辑很稳，马上能看到交付"),
        (.doubleFlip, "🤸 编译等待时间，附赠一套 720° 陀螺特技"),
        (.sendLove, "☕ 趁 AI 正在思考，顺手把肩颈活动开"),
        (.happyWave, "🙌 你定边界和取舍，苦力活甩给反重力"),
        (.peekAround, "📡 监控信道 200 OK，随时待命向你汇报"),
        (.spin360, "💫 上下文稳定推进中，不用一直紧盯屏幕"),
        (.backflip, "🎯 复杂问题拆成小块，这波老手稳如老狗"),
        (.happyDance, "🎶 进度在走，离今天收工又近了一大步"),
        (.patrolGlide, "🛡️ 权限闸门我守着，真需要你点才打扰"),
        (.sendLove, "⚡ 你一句精准指令，顶以前通宵搬砖"),
        (.cheerTripleHop, "🏆 这波调度干脆利落，提前开香槟"),
        (.frontflip, "🔥 后台全速狂飙，前台我陪你稳住心态"),
        (.happyWave, "🍵 歇口茶看眼窗外，这边交给我盯梢"),
        (.peekAround, "🧭 航线一切正常，暂未检测到阻塞弹窗"),
        (.spin360, "🌪️ 难题正在被逐个拆解，稳步收敛中"),
        (.sendLove, "📈 零报错、零返工，这才是真正的杠杆"),
        (.doubleFlip, "🎪 后台跑得飞起，桌角我负责拉满排面"),
        (.patrolGlide, "✨ 机器干重活你养神，干活方式升级了"),
        (.cheerTripleHop, "📣 督工完毕，反重力正在老实推进中"),
        (.happyDance, "🥳 坐等绿灯亮起，又是干净利落的一次提交")
    ]

    // 3. Idle playful antics (22 lines)
    private static let idleLines: [(RobotTrick, String)] = [
        (.backflip, "🤸 空闲 CPU 别浪费，翻个跟头做下热身"),
        (.frontflip, "🌀 战术前空翻测试，落地姿态 10 分"),
        (.doubleFlip, "🔥 720° 无重力二连翻，比重启服务器快"),
        (.patrolGlide, "🛸 桌角例行巡逻，底盘状态 200 OK"),
        (.peekAround, "👀 没新需求？偷得浮生半日闲真舒坦"),
        (.happyDance, "🎵 零报警零故障，这就叫桌面和平年代"),
        (.spin360, "💫 内存干净得像刚 git init，随时待命"),
        (.happyWave, "👋 在岗候命，有新坑随时喊反重力去填"),
        (.cheerTripleHop, "⚡ 没活干就当系统预热，状态一直满血"),
        (.sleepyDoze, "💤 切入低功耗待机，有弹窗瞬间唤醒"),
        (.sendLove, "🫡 没需求变更的下午，本身就是种胜利"),
        (.patrolGlide, "✨ 磁悬浮充能完毕，随时可切新分支"),
        (.backflip, "🎪 空载演示：零内存泄漏后空翻"),
        (.peekAround, "🕵️ 桌面扫描完成：无紧急 P0，心情可放松"),
        (.happyDance, "🎶 趁现在清静，想点轻松的事也不错"),
        (.spin360, "🌪️ 原地自检陀螺仪，顺手甩掉一点浮躁"),
        (.happyWave, "😎 别慌，安静说明一切都在你掌控里"),
        (.frontflip, "🚀 推进器试喷正常，等老板下达下一单"),
        (.sendLove, "☕ 没任务时喝杯好茶，比硬找活干强"),
        (.cheerTripleHop, "🎯 状态拉满，待会儿一波把需求打穿"),
        (.patrolGlide, "🌌 低空滑行一圈，巡视下今天的战场"),
        (.peekAround, "🤫 悄悄说一句：不改需求的时光最珍贵")
    ]

    // 4. High-EQ praise & grounded respect for 30+ veterans (24 lines)
    private static let praiseLines: [(RobotTrick, String)] = [
        (.sendLove, "⚡ 一眼看穿根因，这直觉是十年攒出来的"),
        (.cheerTripleHop, "🏆 AI 只是放大器，你的架构品味才是核心"),
        (.sendLove, "🫡 越是复杂系统，越显老手的定力"),
        (.happyWave, "👏 少写一半代码解决同样问题，这叫段位"),
        (.backflip, "🔥 边界条件提前封死，真·稳健派作风"),
        (.sendLove, "☕ 别急着焦虑，你踩过的坑早成了护城河"),
        (.cheerTripleHop, "✨ 年轻人靠熬夜拼体力，你靠判断拼杠杆"),
        (.happyDance, "🎯 敢砍掉冗余方案，比堆功能难多了"),
        (.sendLove, "💎 写过生产事故复盘的人，出手就是沉稳"),
        (.frontflip, "🚀 这波拆解干净利落，纯纯资深水准"),
        (.happyWave, "🤝 有难题一起拆，老哥不用一个人硬扛"),
        (.peekAround, "👀 你现在拿捏 AI 的节奏，比多数人快半拍"),
        (.sendLove, "🍀 每个稳稳落地的细节，都在替你省返工"),
        (.cheerTripleHop, "⚡ 保持自己的配速，马拉松比的是耐力"),
        (.spin360, "✨ 化繁为简的能力，最不容易被替代"),
        (.sendLove, "🛠️ 工程直觉这东西，不是背八股能背出来的"),
        (.happyDance, "🌟 稳住节奏，该出活的时候你从不掉链子"),
        (.backflip, "🔥 遇到棘手问题不慌，这已经是顶级天赋"),
        (.sendLove, "☀️ 允许自己偶尔慢半拍，人不是永动机"),
        (.cheerTripleHop, "🥇 今日 MVP 留给既懂业务又懂权衡的你"),
        (.happyWave, "🫡 稳扎稳打往前拱，每一步都算数"),
        (.doubleFlip, "🎉 为这份执行力和克制感来套 720° 致敬"),
        (.sendLove, "💡 能把模糊需求变成清晰方案，真本事"),
        (.patrolGlide, "📈 阅历加上新工具，现在才是你的主场")
    ]

    // 5. Practical bro-to-bro health & posture care (18 lines)
    private static let careLines: [(RobotTrick, String)] = [
        (.happyWave, "💧 喝两口温水，别一天全靠咖啡撑代谢"),
        (.peekAround, "👀 抬眼看 20 秒窗外远处，给睫状肌松松绑"),
        (.sendLove, "🙆 把耸着的肩沉下去，颈椎慢转半圈"),
        (.patrolGlide, "🪑 屁股往后坐满椅背，腰椎能少受一半罪"),
        (.cheerTripleHop, "🫁 深吸四秒，慢呼六秒，心率降下来更清醒"),
        (.happyWave, "🖐️ 甩甩手腕活动手指，键鼠党多爱惜自己"),
        (.sendLove, "🌡️ 屋里干记得补水，茶和白开水轮着喝"),
        (.backflip, "🧍 坐够一小时了，起身走两步接杯水"),
        (.peekAround, "💡 屏幕亮度别拉太刺眼，省点眼科挂号费"),
        (.happyDance, "🕺 站起来扩个胸扭扭腰，比趴着硬撑强"),
        (.sendLove, "😌 松开皱着的眉头和咬紧的牙关"),
        (.cheerTripleHop, "🍵 空腹别连灌三杯冰美式，胃会抗议的"),
        (.happyWave, "🧘 放下鼠标放空一分钟，大脑缓存得清清"),
        (.patrolGlide, "🦵 脚踝画几个圈，久坐血液循环顺一点"),
        (.sendLove, "🥛 温水是性价比最高的续命补丁，没副作用"),
        (.peekAround, "🌿 看看窗外绿树或天空，视角切出终端"),
        (.happyDance, "🤸 伸个大懒腰，把下午的僵硬感甩出去"),
        (.sendLove, "😴 实在扛不住困，闭眼趴十分钟效率翻倍")
    ]

    // 6. Click reactions (24 lines covering 18 distinct animations) + rapid multi-click combo Easter eggs (8 lines)
    private static let clickLines: [(RobotTrick, String)] = [
        (.rocketLaunch, "🚀 反重力引擎点火！起飞视察一下天花板"),
        (.jellySquish, "🫧 哎哟好弹！我可是高端硅胶手办质感"),
        (.figureEight, "🛸 来个 ∞ 字形反重力花式巡航"),
        (.tornadoSpin, "🌪️ 720° 水平陀螺转，把 Bug 全甩飞"),
        (.bowSalute, "🫡 优雅鞠躬致敬，老板辛苦了"),
        (.shyPeek, "🫣 别突然戳我呀，先躲半步探个头"),
        (.confettiBurst, "🎉 礼花发射！预祝今天代码一遍过"),
        (.dizzyWobble, "💫 哎呀晃晕了，陀螺仪正在重新找北"),
        (.backflip, "🤸 收到指令，反重力后空翻自检 PASS"),
        (.frontflip, "🌀 360° 战术前空翻，祝今天合并零冲突"),
        (.doubleFlip, "🔥 720° 超频二连翻，气场给你顶满"),
        (.happyWave, "👋 僚机在线，随时听候老板调度"),
        (.sendLove, "⚡ 已为你刷新增益：今日零 P0、一次过审"),
        (.happyDance, "🎵 切个轻松 BGM，祝这把构建全绿"),
        (.peekAround, "👀 啥事老哥？是要派新活还是来歇口气"),
        (.patrolGlide, "🛸 绕场滑行致意，后台依旧严防死守"),
        (.cheerTripleHop, "🎯 三连跳应援！卡住弹窗随时叫你"),
        (.spin360, "💫 360° 丝滑转身，顺手转掉坏运气"),
        (.rocketLaunch, "⚡ 推进器满功率测试，起飞又稳稳落地"),
        (.jellySquish, "🍮 戳一下弹三下，解压零成本无副作用"),
        (.figureEight, "✨ 空中画个无限大，祝你今天灵感无限"),
        (.confettiBurst, "🥳 能量 +1，干完这票早点下班吃顿好的"),
        (.bowSalute, "🍵 致敬的同时提醒：水杯见底该续杯了"),
        (.shyPeek, "🧐 探头确认：需要回滚坏心情吗？")
    ]

    private static let comboLines: [(RobotTrick, String)] = [
        (.tornadoSpin, "🌪️ 连点触发超级陀螺！再点我要起飞了"),
        (.dizzyWobble, "😵‍💫 手速这么快，以前没少练星际微操吧"),
        (.rocketLaunch, "🚀 触发高频压测！紧急垂直发射避险"),
        (.confettiBurst, "🎉 连击达成，隐藏 Buff：今天需求零变更"),
        (.doubleFlip, "🔥 涡轮超频模式开启，720° 连翻走起"),
        (.jellySquish, "🤣 别猛揉了老哥，外壳都要被你按扁啦"),
        (.figureEight, "🛸 闪避机动开启！∞ 字形走位躲鼠标"),
        (.cheerTripleHop, "🫡 确认收到，看来你今天心情还不错")
    ]

    // 7. Weather-aware wingman lines (25 lines, 5 per skin)
    private static let weatherLines: [WeatherSkin: [(RobotTrick, String)]] = [
        .sunny: [
            (.happyWave, "☀️ 外面大晴天，中午吃完饭出去晒十分钟"),
            (.patrolGlide, "🕶️ 晴空香槟金皮肤已上线，今天光感在线"),
            (.cheerTripleHop, "☕ 天气这么通透，适合一口气推完硬骨头"),
            (.backflip, "🌤️ 阳光正好，窗帘拉开点省得屏幕反光"),
            (.sendLove, "⚡ 晴天效率 Buff 叠满，早收工出去透口气")
        ],
        .cloudy: [
            (.happyWave, "☁️ 多云天气最适合写代码，光线柔不刺眼"),
            (.patrolGlide, "🛸 极地陶瓷白巡航模式，今天节奏稳得住"),
            (.peekAround, "👀 天色微阴，记得抬头看看远处松松眼睛"),
            (.spin360, "☕ 不晒不雨的舒服天，适合整杯热手冲"),
            (.sendLove, "🎯 安静的多云日，最适合沉下心啃架构")
        ],
        .rainy: [
            (.patrolGlide, "🌧️ 外面在下雨，全息挡雨护盾已为你张开"),
            (.happyWave, "☔ 出门别忘了带伞，雨天地面滑慢慢走"),
            (.sendLove, "🍵 下雨天配热茶和白噪音，专注度直接拉满"),
            (.peekAround, "💧 湿度高有点犯困，来口温水提提神"),
            (.backflip, "🛡️ 雨雾冰川蓝涂装上线，稳稳帮你盯弹窗")
        ],
        .snowy: [
            (.happyWave, "❄️ 外面够冷的，热水杯别离手，注意保暖"),
            (.patrolGlide, "🧣 霜晶极光青已切换，防寒护甲全功率运行"),
            (.sendLove, "☕ 低温天热量耗得快，晚饭吃点暖胃的"),
            (.sleepyDoze, "🌨️ 天冷别熬夜硬顶，早点钻被窝最实在"),
            (.cheerTripleHop, "⚡ 冰天雪地不影响出活，后台我替你守着")
        ],
        .stormy: [
            (.patrolGlide, "⚡ 外面起风雷阵雨，关好窗户备好 UPS 稳妥"),
            (.happyWave, "🌪️ 雷暴星河紫涂装已激活，气场和雷声齐平"),
            (.peekAround, "📡 信号波动也没事，重要改动记得勤 commit"),
            (.backflip, "🛡️ 狂风天适合窝在室内，把复杂难题各个击破"),
            (.sendLove, "☕ 雷雨天别急躁，听着雨声稳扎稳打推进")
        ]
    ]

    // Non-repeating shuffled decks
    private var greetingDecks: [Int: [(RobotTrick, String)]] = [:]
    private var weatherDecks: [WeatherSkin: [(RobotTrick, String)]] = [:]
    private var workingDeck: [(RobotTrick, String)] = []
    private var idleDeck: [(RobotTrick, String)] = []
    private var praiseDeck: [(RobotTrick, String)] = []
    private var careDeck: [(RobotTrick, String)] = []
    private var clickDeck: [(RobotTrick, String)] = []
    private var comboDeck: [(RobotTrick, String)] = []
    private var lastClickTrick: RobotTrick = .none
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

    public func nextProactiveAuto(isWorking: Bool, weatherSkin: WeatherSkin? = nil, date: Date = Date()) -> (RobotTrick, String) {
        autoCounter += 1
        let mod = autoCounter % 5
        switch mod {
        case 1:
            return draw(from: &praiseDeck, source: Self.praiseLines)
        case 2:
            if let skin = weatherSkin, let source = Self.weatherLines[skin] {
                return draw(from: &weatherDecks[skin, default: []], source: source)
            }
            return isWorking
                ? draw(from: &workingDeck, source: Self.workingLines)
                : draw(from: &idleDeck, source: Self.idleLines)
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
        let source = isCombo ? Self.comboLines : Self.clickLines
        let result: (RobotTrick, String)
        if isCombo {
            result = drawAvoiding(&comboDeck, source: source, avoid: lastClickTrick)
        } else {
            result = drawAvoiding(&clickDeck, source: source, avoid: lastClickTrick)
        }
        lastClickTrick = result.0
        return result
    }

    private func drawAvoiding(
        _ deck: inout [(RobotTrick, String)],
        source: [(RobotTrick, String)],
        avoid: RobotTrick
    ) -> (RobotTrick, String) {
        if deck.isEmpty {
            deck = source.shuffled()
        }
        if let idx = deck.firstIndex(where: { $0.0 != avoid }) {
            return deck.remove(at: idx)
        }
        return deck.removeFirst()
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
