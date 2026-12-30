import Foundation

/// Frequent English words, most common first. Only used to put likely words ahead of rare ones.
enum CommonWords {
    static func rank(of word: String) -> Int? { ranks[word] }

    /// Common words starting with `prefix`, best first. iOS sometimes returns no completions for short prefixes.
    static func completions(for prefix: String, limit: Int = 4) -> [String] {
        let lowered = prefix.lowercased()
        guard !lowered.isEmpty else { return [] }
        return Array(words.lazy.filter { $0.count > lowered.count && $0.hasPrefix(lowered) }.prefix(limit))
    }

    private static let ranks: [String: Int] =
        Dictionary(words.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })

    private static let words: [String] = """
    the to and a of in is it you that for on my with have be this are was not so but me we at can do just your like \
    if all what get out up will about one there from know when how they going time think good would she some more or \
    now see go no an here want then really been work her he back got as him today had did day too right them by need \
    let us well could love people make also our who because over any still off their why much where thanks only way \
    new say thank very his next first take last should home sure into look being never please night after than other \
    always something great even down which before better come these happy feel two few week lol same again thing \
    tomorrow little were things best long life yes made nice give someone hope keep every maybe though working yeah \
    actually ever find tonight help morning tell bad old soon show around hey call show man year said everyone \
    through most already does big doing might getting done try many while trying since start sorry until another \
    anything talk must without thought looking coming nothing put later game stop use weekend friends friend school \
    house left yet wait went leave late early ready world enough part place read free live hours days week meeting \
    email send check family able real pretty both own such end once name having those guys kind phone play point \
    job watch hard believe ask using makes took hear between run months years minutes money wanted against probably \
    each girl food remember saw idea bit guess else change far wish means mean together miss beautiful open pay \
    question questions problem set almost full car birthday reason dinner lunch breakfast coffee team move plan \
    plans meet making saying heard found busy bring three four five number person different fine true wrong high \
    everything somebody anyone important update schedule available interested information project please let's it's \
    i'm don't can't didn't that's i'll you're i've doesn't isn't won't he's she's we're they're there's what's \
    couldn't wouldn't shouldn't haven't wasn't office report review document file version issue support customer \
    service order price website account message answer attached regarding following appreciate opportunity company \
    business client clients contact confirm receive received response forward discuss discussion necessary possible \
    definitely especially usually finally quickly recently currently however although whether during within above \
    below under across behind outside inside another between monday tuesday wednesday thursday friday saturday \
    sunday january february march april june july august september october november december water music movie \
    book story picture video photo party health doctor hospital weather summer winter spring city country street \
    room door table computer internet language english grammar sentence word words write writing wrote written \
    spelling mistake mistakes correct check checking learn learning teacher student class university college \
    interesting exciting amazing awesome excellent perfect terrible difficult easy simple quick slow small large \
    short young beautiful strong tired hungry sick worried excited afraid surprised angry sad glad understand \
    explain agree disagree decide decided decision choose expect experience example experience future past present \
    child children woman women men boy husband wife mother father mom dad brother sister son daughter parents \
    baby dog cat happened happen happens started finished finish continue follow turn turned walk drive travel \
    trip flight airport hotel ticket restaurant store shop buy bought sell sold cost cheap expensive wonderful \
    welcome hello goodbye congratulations sincerely regards best cheers
    """.split { $0 == " " || $0 == "\n" }.map(String.init)
}
