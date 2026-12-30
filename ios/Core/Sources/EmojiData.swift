import Foundation

struct EmojiCategory {
    let name: String
    let symbol: String
    let emoji: [String]
}

/// The emoji people actually use. The full set would push the keyboard close to its memory limit,
/// and iOS closes keyboards that go over it.
enum EmojiData {
    static let categories: [EmojiCategory] = [
        EmojiCategory(name: "Smileys", symbol: "face.smiling", emoji: split("""
        😀 😃 😄 😁 😆 😅 🤣 😂 🙂 🙃 😉 😊 😇 🥰 😍 🤩 😘 😗 😚 😙 🥲 😋 😛 😜 🤪 😝 🤑 🤗 🤭 🫢 🤫 🤔 🫡 🤐 🤨 😐 😑 😶 \
        😏 😒 🙄 😬 😮‍💨 🤥 😌 😔 😪 🤤 😴 😷 🤒 🤕 🤢 🤮 🤧 🥵 🥶 🥴 😵 🤯 🤠 🥳 🥸 😎 🤓 🧐 😕 🫤 😟 🙁 😮 😯 😲 😳 🥺 🥹 😦 \
        😧 😨 😰 😥 😢 😭 😱 😖 😣 😞 😓 😩 😫 🥱 😤 😡 😠 🤬 😈 👿 💀 💩 🤡 👻 👽 🤖 😺 😸 😹 😻 🙈 🙉 🙊
        """)),
        EmojiCategory(name: "People", symbol: "hand.wave", emoji: split("""
        👋 🤚 🖐️ ✋ 🖖 👌 🤌 🤏 ✌️ 🤞 🫰 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 👍 👎 ✊ 👊 🤛 🤜 👏 🙌 🫶 👐 🤲 🤝 🙏 ✍️ 💅 🤳 💪 🧠 👀 👁️ 👅 👄 \
        👶 🧒 👦 👧 🧑 👱 👨 🧔 👩 🧓 👴 👵 🙍 🙎 🙅 🙆 💁 🙋 🙇 🤦 🤷 👮 👷 🤴 👸 🎅 🦸 🧙 🧚 💆 💇 🚶 🏃 💃 🕺 👫 👭 👬 💏 💑 👪
        """)),
        EmojiCategory(name: "Hearts", symbol: "heart", emoji: split("""
        ❤️ 🧡 💛 💚 💙 💜 🖤 🤍 🤎 🩷 🩵 💔 ❤️‍🔥 ❣️ 💕 💞 💓 💗 💖 💘 💝 💋 💯 💢 💥 💫 💦 💨 💬 💭 💤 ✨ ⭐ 🌟 🔥 🎉 🎊 🎈 🎁 🏆 🥇 \
        ✅ ❌ ❓ ❗ ‼️ ⚠️ 🚫 ♻️ ➡️ ⬅️ ⬆️ ⬇️ 🔴 🟠 🟡 🟢 🔵 🟣 ⚫ ⚪
        """)),
        EmojiCategory(name: "Nature", symbol: "leaf", emoji: split("""
        🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐔 🐧 🐦 🐤 🦆 🦅 🦉 🐺 🐴 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🐙 🦀 🐠 🐬 🐳 🦈 🐘 🦒 🐑 🐈 🐕 \
        🌵 🎄 🌲 🌴 🌱 🌿 🍀 🍁 🍂 💐 🌷 🌹 🌺 🌸 🌻 🌞 🌙 🌍 🌈 ☀️ ⛅ ☁️ 🌧️ ⛈️ ❄️ ⛄ 🌊
        """)),
        EmojiCategory(name: "Food", symbol: "fork.knife", emoji: split("""
        🍏 🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🫐 🍒 🍑 🥭 🍍 🥥 🥝 🍅 🥑 🥦 🥒 🌶️ 🌽 🥕 🧄 🧅 🥔 🥐 🍞 🧀 🥚 🍳 🥞 🥓 🍗 🍖 🌭 🍔 🍟 🍕 🥪 🌮 \
        🌯 🥗 🍝 🍜 🍣 🍱 🍚 🍦 🍩 🍪 🎂 🍰 🧁 🍫 🍬 🍿 ☕ 🍵 🥤 🧃 🍺 🍻 🥂 🍷 🍸 🍹 🧉
        """)),
        EmojiCategory(name: "Activities", symbol: "soccerball", emoji: split("""
        ⚽ 🏀 🏈 ⚾ 🎾 🏐 🏓 🏸 🥊 ⛳ 🎣 🎿 🏂 🏋️ 🚴 🏊 🧘 🎮 🎲 🎯 🎳 🎨 🎬 🎤 🎧 🎸 🎹 🥁 🚗 🚕 🚌 🚓 🚑 🚒 🚲 🛵 🏍️ 🚂 ✈️ 🚀 🚢 \
        ⛵ 🏠 🏡 🏢 🏥 🏦 🏨 🏫 🏖️ 🏝️ ⛰️ 🏕️ 🗽 🗼 🌆 🌃
        """)),
        EmojiCategory(name: "Objects", symbol: "lightbulb", emoji: split("""
        📱 💻 ⌨️ 🖥️ 📷 📹 📞 📺 ⏰ ⌛ 🔋 🔌 💡 🔦 💸 💵 💳 💎 🔧 🔨 ⚙️ 🔑 🔒 🔓 🚪 🛏️ 🛁 🧹 🧺 🛒 🎓 👑 👓 🕶️ 👔 👕 👖 👗 👟 👠 🧢 🎒 \
        ✉️ 📧 📦 📅 📈 📉 📋 📌 📎 ✂️ ✏️ 📝 📚 📖 🔍 🔔 🎵 🎶 💊 🩹 🧪 🔗
        """)),
    ]

    private static func split(_ text: String) -> [String] {
        text.split { $0 == " " || $0 == "\n" }.map(String.init)
    }
}

/// Recently used emoji, newest first.
struct RecentEmoji {
    static let limit = 24

    static func adding(_ emoji: String, to list: [String]) -> [String] {
        Array(([emoji] + list.filter { $0 != emoji }).prefix(limit))
    }
}
