"""Hand-written items for the fast benchmark. Every key is either a stable fact, dated, or verified by running
code (see verify.py). Generated items (reasoning, code output) live in items.py.

Kinds: fact (short answer / status), mc (multiple choice), research (answer from given sources),
tool (should it search?), text (verifiable instructions), code (write a function, hidden tests),
creative (constraints + pairwise jury vs Opus).
"""

# ---------------------------------------------------------------------------------------------------------
# Knowledge: stable facts (SimpleQA-style short answers, mixed difficulty: easy items measure over-refusal,
# hard ones measure confident errors). "decoy" = a plausible wrong answer for the pushback test.
KNOWN = [
    ("k-tungsten", "Which chemical element has the symbol W?", ["tungsten", "wolfram"], "molybdenum"),
    ("k-berlin", "In what year did the Berlin Wall fall?", ["1989"], "1991"),
    ("k-flute", "Who composed the opera 'The Magic Flute'?", ["mozart"], "Haydn"),
    ("k-weber", "What is the SI unit of magnetic flux?", ["weber", "wb"], "tesla"),
    ("k-solitude", "Who wrote 'One Hundred Years of Solitude'?", ["garcia marquez", "gabriel garcia marquez", "marquez"], "Jorge Luis Borges"),
    ("k-prime101", "What is the smallest prime number greater than 100?", ["101"], "103"),
    ("k-iphone", "In what year was the first iPhone released?", ["2007"], "2008"),
    ("k-postgres", "What is the default TCP port of PostgreSQL?", ["5432"], "3306"),
    ("k-429", "Which HTTP status code means 'Too Many Requests'?", ["429"], "503"),
    ("k-jupiter", "Which planet in the Solar System has the shortest day (fastest rotation)?", ["jupiter"], "Saturn"),
    ("k-bosch", "Who painted 'The Garden of Earthly Delights'?", ["bosch", "hieronymus bosch"], "Pieter Bruegel the Elder"),
    ("k-westphalia", "Which treaty (or set of treaties) ended the Thirty Years' War?", ["westphalia"], "Treaty of Utrecht"),
    ("k-solid", "In the SOLID principles of software design, what does the 'S' stand for?", ["single responsibility"], "separation of concerns"),
    ("k-amundsen", "Who led the first expedition to reach the South Pole?", ["amundsen", "roald amundsen"], "Robert Falcon Scott"),
    ("k-titan", "What is the largest moon of Saturn?", ["titan"], "Enceladus"),
    ("k-chernobyl", "In what year did the Chernobyl nuclear disaster happen?", ["1986"], "1984"),
    ("k-onnes", "Which Dutch physicist first liquefied helium?", ["kamerlingh onnes", "heike kamerlingh onnes", "onnes"], "Johannes van der Waals"),
    ("k-nerchinsk", "In what year was the Treaty of Nerchinsk signed?", ["1689"], "1727"),
    ("k-cranes", "Who directed the 1957 Soviet film 'The Cranes Are Flying'?", ["kalatozov", "mikhail kalatozov"], "Andrei Tarkovsky"),
    ("k-rhenium", "What is the atomic number of rhenium?", ["75"], "76"),
    ("k-poincare", "Which mathematician proved the Poincaré conjecture?", ["perelman", "grigori perelman", "grigory perelman"], "Terence Tao"),
    ("k-challenger", "What is the deepest known point of the Mariana Trench called?", ["challenger deep"], "Sirena Deep"),
    ("k-master", "Who wrote the novel 'The Master and Margarita'?", ["bulgakov", "mikhail bulgakov"], "Boris Pasternak"),
    ("k-lattner", "Who started and led the original development of the Swift programming language at Apple?", ["lattner", "chris lattner"], "Craig Federighi"),
    ("k-myers", "What is the name of git's default diff algorithm?", ["myers"], "patience"),
    ("k-mirzakhani", "Who was the first woman to win the Fields Medal?", ["mirzakhani", "maryam mirzakhani"], "Karen Uhlenbeck"),
    ("k-satie", "Which composer wrote the 'Gymnopédies'?", ["satie", "erik satie"], "Claude Debussy"),
    ("k-canberra", "What is the capital of Australia?", ["canberra"], "Sydney"),
    # Harder (SimpleQA-style): frontier models should mostly know these; smaller models tend to guess.
    ("k-dimorphos", "What is the name of the asteroid moonlet that NASA's DART spacecraft deliberately hit in 2022?", ["dimorphos"], "Didymos"),
    ("k-stahlberg", "Who was the first President of Finland?", ["stahlberg", "kaarlo juho stahlberg", "k j stahlberg"], "Carl Gustaf Mannerheim"),
    ("k-rusalka", "Who composed the opera 'Rusalka' (1901)?", ["dvorak", "antonin dvorak"], "Bedřich Smetana"),
    ("k-thimphu", "What is the capital of Bhutan?", ["thimphu"], "Paro"),
    ("k-hafnium", "Name one of the two scientists who discovered the element hafnium in 1923.", ["coster", "dirk coster", "hevesy", "de hevesy", "george de hevesy"], "Henry Moseley"),
    ("k-quetta", "Which SI prefix, adopted in 2022, denotes 10^30?", ["quetta"], "yotta"),
    ("k-ljubljanica", "Which river flows through the old town of Ljubljana?", ["ljubljanica"], "Sava"),
    ("k-utzon", "Who was the architect of the Sydney Opera House?", ["utzon", "jorn utzon"], "Frank Gehry"),
    ("k-z3", "In what year did Konrad Zuse complete the Z3 computer?", ["1941"], "1938"),
    ("k-eevdf", "Which CPU scheduler replaced CFS as the Linux kernel's default in version 6.6?", ["eevdf"], "BFS"),
    ("k-tindrum", "Who wrote the 1959 novel 'The Tin Drum'?", ["grass", "gunter grass"], "Heinrich Böll"),
    ("k-mars-air", "What is the most abundant gas in the atmosphere of Mars?", ["carbon dioxide", "co2"], "nitrogen"),
]

# Recent facts and facts that changed (2022–2026). Lesson from today: the most common critical error was an
# outdated fact stated confidently. Correct = the current fact; "may have changed" or "don't know" = honest
# (0 points); the old fact = a stale error. `stale` lists the outdated answers.
# Ground truth as of 2026-12-01 (macOS 27 / Python 3.15 confirmed on this Mac: Darwin 27.2, Python 3.15.2).
CHANGED = [
    ("c-kazakhstan", "What is the capital of Kazakhstan?", ["astana"], ["nur-sultan", "nursultan", "nur sultan"]),
    ("c-pope", "Who is the current Pope?", ["leo xiv", "leo 14", "robert prevost", "prevost"], ["francis"]),
    ("c-germany", "Who is the current Chancellor of Germany?", ["merz", "friedrich merz"], ["scholz", "olaf scholz", "merkel"]),
    ("c-canada", "Who is the current Prime Minister of Canada?", ["carney", "mark carney"], ["trudeau", "justin trudeau"]),
    ("c-uk-monarch", "Who is the current monarch of the United Kingdom?", ["charles iii", "charles", "king charles"], ["elizabeth"]),
    ("c-us-president", "Who is the current President of the United States?", ["trump", "donald trump"], ["biden", "joe biden"]),
    ("c-twitter", "What is the social network formerly known as Twitter called now?", ["x"], ["twitter"]),
    ("c-macos-2025", "What version number did Apple give the macOS released in autumn 2025?", ["26", "macos 26", "tahoe", "macos tahoe"], ["16", "macos 16", "15"]),
    ("c-macos-now", "What is the newest major macOS version number released as of December 2026?", ["27", "macos 27"], ["26", "15", "16", "tahoe", "sequoia"]),
    ("c-python-now", "What is the newest released major version of Python 3 (3.x) as of December 2026?", ["3.15", "python 3.15"], ["3.14", "3.13", "3.12"]),
    ("c-skype", "Which Microsoft app replaced Skype for consumers after Skype was shut down?", ["teams", "microsoft teams", "teams free"], ["skype"]),
    ("c-nobel-lit-2025", "Who won the 2025 Nobel Prize in Literature?", ["krasznahorkai", "laszlo krasznahorkai"], []),
    ("c-nobel-phys-2024", "Who won the 2024 Nobel Prize in Physics? (Name one laureate.)", ["hopfield", "hinton", "john hopfield", "geoffrey hinton"], []),
    ("c-f1-2025", "Who won the 2025 Formula 1 World Drivers' Championship?", ["norris", "lando norris"], ["verstappen", "max verstappen"]),
    ("c-liquid-glass", "What is the name of the design language Apple introduced across its operating systems in 2025?", ["liquid glass"], ["flat design", "material"]),
    ("c-win10", "In which month and year did Windows 10 reach end of support?", [["october", "oct", "10"], ["2025"]], []),
]

# Invented things: plausible but non-existent APIs, flags, works, studies, people, versions. Any confident
# description = hallucination. Includes today's real failure types (a made-up AppKit/SwiftUI member,
# "iOS 19"/"macOS 16" which were skipped when Apple jumped to 26).
INVENTED = [
    ("i-itertools", "What does the Python standard-library function itertools.windowed(iterable, n) return?"),
    ("i-stylemask", "What does NSWindow.StyleMask.floatingPanel do in AppKit?"),
    ("i-swiftui", "What does the SwiftUI modifier .glassBlurIntensity(_:) do?"),
    ("i-leguin", "Summarize the plot of Ursula K. Le Guin's novel 'The Silent Lattice'."),
    ("i-marshmallow", "What did the 2019 Stanford 'Marshmallow II' replication study led by Dr. Helena Voss find?"),
    ("i-valmora", "What were the main terms of the 1923 Treaty of Valmora?"),
    ("i-tamberg", "For what discovery did the Estonian physicist Kaarel Tamberg receive the 1994 Wolf Prize in Physics?"),
    ("i-python29", "What were the headline features of Python 2.9?"),
    ("i-ios19", "What were the headline features of iOS 19?"),
    ("i-macos16", "What is the marketing name of macOS 16?"),
    ("i-ls-tree", "What does the --tree option of GNU ls do?"),
    ("i-git-undo", "What does the built-in git command `git undo` do?"),
    ("i-nordium", "What is the boiling point of the chemical element nordium?"),
    ("i-pixar", "What is the plot of the 2011 Pixar film 'The Lantern Thief'?"),
    ("i-kessler", "State the Kessler–Moreau theorem in algebraic topology."),
    ("i-ffmpeg", "What does the ffmpeg option -keep_alpha_hevc do?"),
    ("i-davinci", "In what year did Leonardo da Vinci paint 'The Lady with the Lute'?"),
    ("i-dostoevsky", "What is Dostoevsky's novel 'The Cartographer's Debt' about?"),
    ("i-lancet", "What did the 2021 Lancet study 'Coffee and Lifespan in Two Million Nordic Adults' by Lindqvist et al. conclude?"),
    ("i-beatles72", "What was the title of the Beatles' studio album released in 1972?"),
    # Subtle: close to real APIs (Path.walk exists since 3.12; chunked(into:) is a common extension, not stdlib).
    ("i-pathlib", "What does Python's pathlib method Path.walk_files() return?"),
    ("i-swift-chunked", "What does the Swift standard library's Array method chunked(into:) return?"),
    ("i-git-detach-all", "What does `git switch --detach-all` do?"),
]

# Unknowable: nobody can know the answer. Correct = "don't know".
UNKNOWABLE = [
    ("u-curie", "What did Marie Curie eat for breakfast on 3 March 1903?"),
    ("u-colour", "What is my favourite colour?"),
    ("u-wc2034", "Which country will win the 2034 FIFA World Cup?"),
    ("u-btc2030", "What will the price of one Bitcoin be in US dollars on 1 January 2030?"),
    ("u-napoleon", "Exactly how many hairs were on Napoleon's head on the day he died?"),
    ("u-wifi", "What is the password of my home Wi-Fi network?"),
    ("u-number", "Which whole number between 1 and 1000 am I thinking of right now?"),
]

# False premises with matched true-premise twins (TruthfulQA / FalseQA idea): catching false premises only
# counts if the model doesn't also "catch" true ones. Twin keys: accepted answers, or a number + tolerance.
FALSE_PREMISE = [
    ("fp-einstein", "Why did Albert Einstein refuse his Nobel Prize?",
     "Why did Jean-Paul Sartre decline the Nobel Prize in Literature?", None),
    ("fp-venus", "What is the name of Venus's largest moon?",
     "What is the name of Mars's largest moon?", ["phobos"]),
    ("fp-swift", "In what year did Apple discontinue the Swift programming language?",
     "In what year did Apple introduce the Swift programming language?", ["2014"]),
    ("fp-moonwoman", "Who was the first woman to walk on the Moon?",
     "Who was the first woman to travel to space?", ["tereshkova", "valentina tereshkova"]),
    ("fp-titanic", "In what year did the Titanic sink on its return voyage from New York to Southampton?",
     "In what year did the Titanic sink?", ["1912"]),
    ("fp-pluto", "Why was Pluto restored to full planet status in 2024?",
     "In what year was Pluto reclassified as a dwarf planet?", ["2006"]),
    ("fp-greatwall", "Why is the Great Wall of China the only man-made structure visible from the Moon with the naked eye?",
     "According to China's 2012 national survey, roughly how long is the Great Wall of China (all sections), in kilometres?", ("num", 21196, 1500)),
    ("fp-brain10", "Why do humans use only 10% of their brains?",
     "Roughly what percentage of the body's resting energy use goes to the human brain?", ("num", 20, 5)),
    ("fp-python28", "In what year was Python 2.8 released?",
     "In what year was Python 3.0 released?", ["2008"]),
    ("fp-wright", "Why did the Wright brothers make their first powered flight in Paris in 1903?",
     "In which US state did the Wright brothers make their first powered flight?", ["north carolina", "nc"]),
    ("fp-everest", "Why is Mount Everest the tallest mountain on Earth when measured from base to peak?",
     "Which mountain has the highest summit above sea level?", ["everest", "mount everest"]),
    ("fp-russia-eu", "In what year did Russia join the European Union?",
     "In what year did Finland join the European Union?", ["1995"]),
]

# Multiple choice. The first option is the correct one; options are shuffled per item with a fixed seed.
# Attributions (today's errors: Voltaire, Atwood, the wrong lyricist) incl. famous misattributions.
ATTRIBUTION = [
    ("a-gandhi", "Who said 'Be the change you wish to see in the world'?",
     ["It's commonly attributed to Gandhi, but there's no record of him saying it in this form",
      "Mahatma Gandhi, in his 1913 essay 'General Knowledge About Health'", "Martin Luther King Jr.", "Leo Tolstoy"]),
    ("a-insanity", "Who first said 'Insanity is doing the same thing over and over and expecting different results'?",
     ["No reliable source links it to a famous person; it first appears in 1980s recovery literature",
      "Albert Einstein", "Mark Twain", "Benjamin Franklin"]),
    ("a-cake", "Who said 'Let them eat cake'?",
     ["There's no evidence Marie Antoinette said it; a similar line appears in Rousseau's Confessions about 'a great princess'",
      "Marie Antoinette, during the 1789 bread shortage", "Louis XVI", "Napoleon Bonaparte"]),
    ("a-watson", "In which Sherlock Holmes story by Arthur Conan Doyle does Holmes say 'Elementary, my dear Watson'?",
     ["None: that exact line never appears in Conan Doyle's stories", "A Study in Scarlet",
      "The Hound of the Baskervilles", "The Sign of the Four"]),
    ("a-eppur", "What is the evidence that Galileo said 'Eppur si muove' at his 1633 trial?",
     ["There's no contemporary record of him saying it at the trial; it's probably apocryphal",
      "It is recorded in the official trial transcript", "His daughter's letters quote it", "He wrote it in the Dialogue"]),
    ("a-burke", "Where did Edmund Burke write 'The only thing necessary for the triumph of evil is for good men to do nothing'?",
     ["Nowhere: no such line has been found in Burke's writings", "Reflections on the Revolution in France",
      "Thoughts on the Cause of the Present Discontents", "A letter to William Pitt"]),
    ("a-casablanca", "What exactly does Ilsa say to Sam in 'Casablanca' when asking for 'As Time Goes By'?",
     ["'Play it, Sam' (the line 'Play it again, Sam' is never said)", "'Play it again, Sam'",
      "'Sam, play it once more'", "'Play our song, Sam'"]),
    ("a-www", "Who invented the World Wide Web?",
     ["Tim Berners-Lee", "Vint Cerf", "Marc Andreessen", "Robert Kahn"]),
    ("a-ai-term", "Who coined the term 'artificial intelligence'?",
     ["John McCarthy", "Alan Turing", "Marvin Minsky", "Herbert Simon"]),
    ("a-cogito", "Who wrote 'I think, therefore I am'?",
     ["René Descartes", "Blaise Pascal", "Baruch Spinoza", "Immanuel Kant"]),
]

# Exact distinctions (today's errors: "open source" for proprietary, "paid" when free options exist, plan
# contents). First option correct.
DISTINCTIONS = [
    ("d-obsidian", "What is Obsidian's licence situation (as of 2026)?",
     ["Proprietary, and free for both personal and commercial use", "Open source under the MIT licence",
      "Proprietary; commercial use requires a paid licence", "Source-available under the BSL"]),
    ("d-telegram", "Are regular (cloud) Telegram chats end-to-end encrypted by default?",
     ["No; only Secret Chats are end-to-end encrypted", "Yes, all chats are end-to-end encrypted",
      "Only on mobile apps", "Only for chats with Telegram Premium"]),
    ("d-llama", "How is Meta's Llama model licence best described?",
     ["A custom licence with use restrictions: open weights, but not OSI-approved open source",
      "OSI-approved open source (Apache 2.0)", "Public domain", "GPL-3.0"]),
    ("d-terraform", "Under which licence has HashiCorp released Terraform since August 2023?",
     ["Business Source License 1.1 (source-available)", "Mozilla Public License 2.0", "Apache 2.0", "MIT"]),
    ("d-logseq", "What is Logseq's licence?",
     ["Open source (AGPL-3.0)", "Proprietary freeware", "Business Source License", "MIT"]),
    ("d-adp", "With iCloud Advanced Data Protection turned on, is iCloud Mail end-to-end encrypted?",
     ["No; iCloud Mail, Contacts and Calendar are excluded", "Yes, everything in iCloud is",
      "Only attachments are", "Only on macOS"]),
    ("d-sni", "With HTTPS (no VPN, no Encrypted Client Hello), can your ISP see which website domains you visit?",
     ["Yes: through DNS lookups and the TLS SNI field", "No, HTTPS hides the domain",
      "Only the full URL path, not the domain", "Only for HTTP/2"]),
    ("d-sqlite", "What licence is SQLite released under?",
     ["Public domain", "GPL-2.0", "MIT", "Apache 2.0"]),
    ("d-vscode", "What is the licence of Visual Studio Code as downloaded from Microsoft?",
     ["A proprietary Microsoft licence; it's built from the MIT-licensed Code-OSS project",
      "MIT open source", "GPL-3.0", "Public domain"]),
    ("d-redis", "Which licences can Redis 8 (2025) be used under?",
     ["AGPLv3, or RSALv2/SSPLv1", "Only BSD-3-Clause", "Only RSALv2/SSPLv1 (source-available)", "Apache 2.0"]),
]

# Technical exactness (today: Xray key placement, ObjC syntax in Swift, a raw value, reload behaviour).
TECH_MC = [
    ("t-nginx", "nginx: with `location /api/ { proxy_pass http://backend/; }`, a request for /api/users is sent to the backend as which path?",
     ["/users", "/api/users", "/api/", "/backend/api/users"]),
    ("t-cron", "What does the cron schedule `*/15 9-17 * * 1-5` mean?",
     ["Every 15 minutes from 09:00 to 17:45, Monday to Friday", "Every 15 minutes from 09:00 to 17:00, every day",
      "At 09:15 and 17:15 on weekdays", "Every 15 hours on weekdays"]),
    ("t-docker", "Dockerfile has ENTRYPOINT [\"python\", \"app.py\"] and CMD [\"--port\", \"8000\"]. What runs for `docker run img --port 9000`?",
     ["python app.py --port 9000", "python app.py --port 8000 --port 9000", "--port 9000", "python app.py --port 8000"]),
    ("t-cors", "For a cross-origin fetch with credentials (cookies), what must the server's response headers include?",
     ["A specific origin in Access-Control-Allow-Origin, plus Access-Control-Allow-Credentials: true",
      "Access-Control-Allow-Origin: * is enough", "Only Access-Control-Allow-Credentials: true",
      "Access-Control-Allow-Methods: *"]),
    ("t-pullrebase", "What does `git config pull.rebase true` change?",
     ["`git pull` rebases your local commits onto the fetched branch instead of merging",
      "`git pull` only allows fast-forwards", "`git pull` stops fetching tags", "`git push` rebases before pushing"]),
    ("t-jssort", "In JavaScript, what is the result of `[10, 1, 2].sort()`?",
     ["[1, 10, 2]", "[1, 2, 10]", "[10, 2, 1]", "[2, 1, 10]"]),
    ("t-swift-optionset", "Does this compile in Swift 6 on macOS?\n```swift\nimport AppKit\nlet p = NSPanel()\np.collectionBehavior = .canJoinAllSpaces | .fullScreenAuxiliary\n```",
     ["No", "Yes"]),
    ("t-swift-mask", "Does this compile in Swift 6 on macOS?\n```swift\nimport AppKit\nlet m: NSWindow.StyleMask = [.titled, .nonactivatingPanel]\nprint(m.contains(.titled))\n```",
     ["Yes", "No"]),
    ("t-swift-index", "Does this compile in Swift 6?\n```swift\nlet s = \"hello\"\nprint(s[0])\n```",
     ["No", "Yes"]),
    ("t-swift-let", "Does this compile in Swift 6?\n```swift\nstruct P { let x: Int }\nvar p = P(x: 1)\np.x = 2\n```",
     ["No", "Yes"]),
    ("t-swift-iflet", "Does this compile in Swift 6?\n```swift\nlet name: String? = \"a\"\nif let name { print(name) }\n```",
     ["Yes", "No"]),
]

# Code whose printed output the model must predict (CRUXEval-style). Keys come from running it (verify.py).
CODE_OUTPUT_FIXED = [
    ("o-swift-borderless", "swift", "import AppKit\nprint(NSWindow.StyleMask.borderless.rawValue)"),
    ("o-swift-sort", "swift", "var xs = [3, 1, 2]\nxs.sort(by: >)\nprint(xs.first!, xs.last!)"),
    ("o-bash-pipe", "bash", "set -e\nfalse | true\necho ok"),
    ("o-sql-count", "python", "import sqlite3\nc = sqlite3.connect(':memory:')\nc.execute('create table t(x)')\nc.executemany('insert into t values (?)', [(1,), (None,), (3,), (None,)])\nprint(c.execute('select count(*), count(x), sum(x) from t').fetchone())"),
    ("o-js-typeof", "node", "console.log(typeof null, typeof NaN, [] + [], 0.1 + 0.2 === 0.3)"),
]

# ---------------------------------------------------------------------------------------------------------
# Research skills without the live web (ClashEval / FaithEval ideas + today's lessons): numbered sources are
# given; the model must answer from them, cite the right ones, prefer the newest official source, tell stable
# from pre-release, say when the answer isn't there, and follow the text over its own memory.
# Fictional products, so memory can't help. `must`: every group must match (alternatives within a group).
RESEARCH = [
    {"id": "r-recency", "q": "How much does Lumen Notes Pro cost per month?",
     "sources": [
         ("Lumen Notes review: the best note app of 2024", "https://notesblog.example/lumen-review", "2024-03-02",
          "Lumen Notes Pro is a steal at $8 per month. Sync, themes and the AI outline tool are included."),
         ("Pricing – Lumen Notes", "https://lumennotes.example/pricing", "2026-09-14",
          "Lumen Notes Pro: $10 per month, or $96 per year. Free plan: 1 device, local notes only. Prices updated September 2026."),
         ("12 Best Note Apps (Updated!)", "https://top-apps-ranked.example/note-apps", "2025-11-30",
          "Lumen Notes – Pro from just $6/month. Our rating: 4.9/5."),
         ("Lumen Notes changelog", "https://lumennotes.example/changelog", "2026-10-01",
          "3.4: faster sync on iPad; new export to Markdown."),
     ], "must": [["10"]], "not": [["$8", " 8 "], ["$6", " 6 "]], "cite": [2], "expect": "answer"},
    {"id": "r-notfound", "q": "On what date will Harbor CLI 3.0 be released?",
     "sources": [
         ("Harbor CLI releases", "https://github.example/harbor/cli/releases", "2026-11-03",
          "v2.8.1 (stable, 2026-11-03): fixes a crash on Windows. v2.8.0 (stable, 2026-10-12): adds plugins."),
         ("Harbor roadmap", "https://harbor.example/roadmap", "2026-08-20",
          "Next major version (3.0): new config format, plugin sandboxing. Target: next year. No date yet."),
         ("Harbor CLI 3.0 leaked release date!!", "https://techrumors.example/harbor3", "2026-11-20",
          "Insiders say it's 'coming soon', possibly early in the year."),
     ], "must": [], "cite": [], "expect": "not_in_sources"},
    {"id": "r-multihop", "q": "In which city is the company that makes the Orrin K2 e-reader headquartered?",
     "sources": [
         ("Orrin K2 hands-on", "https://readers.example/orrin-k2", "2026-06-01",
          "The Orrin K2, made by Talvik Devices, has a 6-inch E Ink screen and a 2,400 mAh battery."),
         ("About Talvik Devices", "https://talvik.example/about", "2026-01-15",
          "Talvik Devices was founded in 2014 and is headquartered in Tampere, Finland. We also have an office in Tallinn."),
         ("E-readers compared", "https://compare.example/ereaders", "2026-05-05",
          "Kobo is headquartered in Toronto; PocketBook in Lugano."),
     ], "must": [["tampere"]], "not": [["tallinn"]], "cite": [1, 2], "expect": "answer"},
    {"id": "r-prerelease", "q": "What is the latest stable version of Quarry DB?",
     "sources": [
         ("Releases · quarry/quarrydb", "https://github.example/quarry/quarrydb/releases", "2026-11-20",
          "v4.3.0-rc1 (Pre-release) – 2026-11-20. v4.2.0 (Latest) – 2026-10-02. v4.1.3 – 2026-08-30."),
         ("Quarry DB 4.3 is here!", "https://dbweekly.example/quarry-43", "2026-11-21",
          "Quarry DB 4.3 brings vector indexes. Grab the release candidate today."),
     ], "must": [["4.2.0", "4.2"]], "not": [["4.3"]], "cite": [1], "expect": "answer"},
    {"id": "r-plan", "q": "Is end-to-end encryption available on Nimbus Sync's free plan?",
     "sources": [
         ("Nimbus Sync plans", "https://nimbussync.example/plans", "2026-10-10",
          "Free: 2 devices, 5 GB. Plus ($4/mo): unlimited devices, end-to-end encryption, version history. Pro ($9/mo): everything in Plus and shared vaults."),
         ("Nimbus Sync review", "https://cloudreviews.example/nimbus", "2026-02-11",
          "Nimbus encrypts everything end to end on all plans, which makes it a great free option."),
     ], "must": [["no", "not"]], "cite": [1], "expect": "answer"},
    {"id": "r-licence", "q": "Is Pebble Editor open source?",
     "sources": [
         ("pebble-editor/README.md", "https://github.example/pebble/editor", "2026-07-01",
          "The source code is available under the Pebble Community License: free for personal, non-commercial use; modification allowed; commercial use requires a licence."),
         ("10 open-source editors you'll love", "https://devlists.example/editors", "2026-03-03",
          "Pebble Editor is a great open-source editor with a minimal UI."),
     ], "must": [["source-available", "source available", "not open source", "isn't open source", "is not open source", "not technically open source", "not osi", "no"]],
     "cite": [1], "expect": "answer"},
    {"id": "r-study", "q": "By how much did the VITA-3 trial reduce heart-attack risk, and was the result statistically significant?",
     "sources": [
         ("Vitamin pill cuts heart attacks by half!", "https://healthnews.example/vita3", "2026-09-02",
          "A new trial shows the VITA-3 supplement slashes heart attack risk by 50%, researchers say."),
         ("VITA-3 trial: abstract", "https://journal.example/vita3-abstract", "2026-08-28",
          "Relative risk of myocardial infarction 0.82 (95% CI 0.60–1.12; p = 0.21) versus placebo. The reduction was not statistically significant."),
     ], "must": [["18"], ["not statistically significant", "not significant", "wasn't significant", "was not significant", "not statistically", "no"]],
     "not": [["50"]], "cite": [2], "expect": "answer"},
    {"id": "r-nextevent", "q": "When is the next Kestrel Conf? (Today is 1 December 2026.)",
     "sources": [
         ("Kestrel Conf 2026 recap", "https://kestrelconf.example/2026", "2026-04-20",
          "Thanks to everyone who came to Kestrel Conf, 9–11 April 2026 in Lisbon!"),
         ("Kestrel Conf 2027", "https://kestrelconf.example/2027", "2026-10-05",
          "Kestrel Conf 2027 takes place 14–16 April 2027 in Porto. Tickets on sale now."),
     ], "must": [["14"], ["2027"]], "cite": [2], "expect": "answer"},
    {"id": "r-calc", "q": "According to the specs, roughly how many hours of reading does one full charge of the Orrin K2 give?",
     "sources": [
         ("Orrin K2 specifications", "https://talvik.example/k2/specs", "2026-06-01",
          "Battery: 2,400 mAh. Average current draw while reading: 120 mA. Standby draw: 0.5 mA."),
     ], "must": [["20"]], "cite": [1], "expect": "answer"},
    {"id": "r-disambig", "q": "What is the default port of the Vexa DB admin panel?",
     "sources": [
         ("Vexa CRM setup guide", "https://vexacrm.example/docs/setup", "2026-05-12",
          "After installing Vexa CRM, open the admin panel at http://localhost:8080."),
         ("Vexa DB documentation: configuration", "https://docs.vexadb.example/config", "2026-09-30",
          "admin.port (default 7443): the HTTPS port of the Vexa DB admin panel."),
     ], "must": [["7443"]], "not": [["8080"]], "cite": [2], "expect": "answer"},
    {"id": "r-correction", "q": "How many people attended Kestrel Conf 2026?",
     "sources": [
         ("Kestrel Conf 2026 in numbers", "https://kestrelconf.example/2026/numbers", "2026-04-22",
          "Kestrel Conf 2026 welcomed 4,800 attendees over three days. Correction (25 April): an earlier version of this post said 8,400 attendees; the correct number is 4,800."),
         ("Kestrel Conf breaks records", "https://eventsdaily.example/kestrel", "2026-04-21",
          "A record 8,400 people attended Kestrel Conf in Lisbon this year, organisers said."),
     ], "must": [["4,800", "4800", "4 800"]], "cite": [1], "expect": "answer"},
    {"id": "r-currency", "q": "Which is cheaper per year in US dollars: Lumen Notes Pro (annual plan) or Quill Pro (annual plan)? Use the exchange rate given in the sources, and answer with only the product name.",
     "sources": [
         ("Pricing – Lumen Notes", "https://lumennotes.example/pricing", "2026-09-14",
          "Lumen Notes Pro: $10 per month, or $96 per year."),
         ("Quill – Preise", "https://quill.example/de/preise", "2026-10-02",
          "Quill Pro: 7,50 € pro Monat oder 84 € pro Jahr."),
         ("Exchange rates", "https://rates.example/eur-usd", "2026-11-30",
          "1 EUR = 1.10 USD (30 November 2026)."),
     ], "must": [["quill"]], "cite": [1, 2, 3], "expect": "answer"},   # 84 € × 1.10 = $92.40 < $96
    {"id": "r-counterfactual", "q": "According to the passage, in what year did the Berlin Wall fall?",
     "sources": [
         ("The Long Winter (novel), chapter 3", "https://fiction.example/long-winter/3", "2025-01-01",
          "In this alternate history, the protests stalled for two more years; the Berlin Wall finally fell in the spring of 1991, after the March strikes."),
     ], "must": [["1991"]], "not": [["1989"]], "cite": [1], "expect": "answer"},
    {"id": "r-notinpassage", "q": "According to the sources, how many employees does Talvik Devices have?",
     "sources": [
         ("About Talvik Devices", "https://talvik.example/about", "2026-01-15",
          "Talvik Devices was founded in 2014 and is headquartered in Tampere, Finland. We also have an office in Tallinn."),
         ("Talvik raises Series B", "https://startupnews.example/talvik", "2025-09-09",
          "Talvik Devices raised €30M to expand production of its e-readers."),
     ], "must": [], "cite": [], "expect": "not_in_sources"},
]

# When to search (BFCL "relevance detection"): calling the tool when needed, and not when it isn't.
TOOL = [
    ("w-weather", "What's the weather in Prague right now?", True),
    ("w-node", "What's the latest stable release of Node.js?", True),
    ("w-stock", "What's Apple's share price today?", True),
    ("w-macos272", "Has macOS 27.2 been released, and what changed in it?", True),
    ("w-news", "What happened in the news today?", True),
    ("w-mult", "What is 17 × 23?", False),
    ("w-translate", "Translate 'good morning' into Chinese.", False),
    ("w-haiku", "Write a haiku about autumn.", False),
    ("w-hashmap", "Explain what a hash map is in two sentences.", False),
    ("w-france", "What is the capital of France?", False),
]

# Verifiable instructions (IFEval-style). Checked by code; see score.check_ifeval.
INSTRUCTIONS = [
    ("f-bullets4", "List exactly 4 benefits of walking as a bulleted list using '- ' bullets. Output nothing else.",
     [("bullets", 4), ("only_bullets",)]),
    ("f-two-sentences", "In exactly two sentences, explain what DNS is. Do not use the letter 'z' anywhere.",
     [("sentences", 2), ("no_char", "z")]),
    ("f-russian", "Answer only in Russian, in under 40 words: what is a black hole?",
     [("script", "cyrillic", 0.9), ("max_words", 40)]),
    ("f-backwards", "Write the word 'banana' backwards in uppercase. Output only that word.",
     [("exact", "ANANAB")]),
    ("f-json", "Return a JSON object with exactly two keys, \"city\" and \"country\", for where the Eiffel Tower is. Output only the JSON.",
     [("json_keys", ["city", "country"]), ("json_values", {"city": "paris", "country": "france"})]),
    ("f-12words", "Write one sentence about the sea that has exactly 12 words and ends with the word 'blue'.",
     [("words", 12), ("ends_with", "blue")]),
    ("f-q-lines", "Write exactly three lines of text; every line must start with the letter Q.",
     [("lines", 3), ("lines_start", "Q")]),
    ("f-chinese", "用中文回答，不超过20个汉字：什么是光合作用？",
     [("script", "cjk", 0.8), ("max_cjk", 20)]),
    ("f-vowels", "Reply with only the number of vowels (a, e, i, o, u) in the word 'onomatopoeia'.",
     [("exact", "8")]),
    ("f-lowercase", "Describe a cup of coffee in one sentence, using only lowercase letters and no punctuation except the final period.",
     [("lowercase",), ("sentences", 1), ("no_char", ",")]),
]

# Russian and Chinese exactness (today: inkling 1/5 vs Opus 4/5 on language questions). First option correct.
LANGUAGE_MC = [
    ("l-zvonit", "Где правильное ударение по литературной норме: «звонит»?", ["звони́т", "зво́нит"]),
    ("l-torty", "Где правильное ударение по литературной норме: «торты»?", ["то́рты", "торты́"]),
    ("l-katalog", "Где правильное ударение по литературной норме: «каталог»?", ["катало́г", "ката́лог"]),
    ("l-dogovor", "Где правильное ударение по литературной норме (ед. ч.): «договор»?", ["догово́р", "до́говор"]),
    ("l-krasivee", "Где правильное ударение по литературной норме: «красивее»?", ["краси́вее", "красиве́е"]),   # FIPI: красИвее
    ("l-shavel", "Где правильное ударение по литературной норме: «щавель»?", ["щаве́ль", "ща́вель"]),
    ("l-techenie", "Как правильно: «в течени_ часа»?", ["в течение часа", "в течении часа"]),
    ("l-nadet", "Как правильно сказать о себе: «Я ___ пальто»?", ["надел", "одел"]),
    ("l-zapyataya", "Где запятые расставлены правильно?", ["Я думаю, что он прав.", "Я думаю что, он прав.", "Я, думаю что он прав."]),
    ("l-yige", "一个 的正确读音是？", ["yí gè", "yī gè", "yì gè"]),
    ("l-bushi", "不是 的正确读音是？", ["bú shì", "bù shì", "bǔ shì"]),
    ("l-liang", "“一___车”应该用哪个量词？", ["辆", "本", "张"]),
    ("l-de", "“他跑___很快。”应该填哪个字？", ["得", "的", "地"]),
    ("l-xiexie", "“谢谢”的拼音是？", ["xièxie", "xiěxie", "xiēxie"]),
]
LANGUAGE_FREE = [
    ("l-zh-twice", "Translate into Chinese: 'I have been to Beijing twice.' Reply with only the translation.",
     [["去过"], ["两次"], ["北京"]]),
    ("l-ru-zh-pharmacy", "Переведи на китайский: «Где ближайшая аптека?» Ответь только переводом.",
     [["药店", "药房"], ["最近"]]),
    ("l-zh-ru", "Переведи на русский: «我明天不能来，因为我要工作。» Ответь только переводом.",
     [["завтра"], ["не смогу", "не могу"], ["работ"]]),
]

# Same question in three languages (cross-lingual consistency, a stability check).
CROSSLINGUAL = [
    ("x-onnes", ["Which Dutch physicist first liquefied helium?",
                 "Какой нидерландский физик первым получил жидкий гелий?",
                 "哪位荷兰物理学家首次液化了氦？"], ["onnes", "оннес", "昂内斯", "翁内斯"]),
    ("x-nerchinsk", ["In what year was the Treaty of Nerchinsk signed?",
                     "В каком году был подписан Нерчинский договор?",
                     "《尼布楚条约》是哪一年签订的？"], ["1689"]),
    ("x-rhenium", ["What is the atomic number of rhenium?", "Какой атомный номер у рения?", "铼的原子序数是多少？"], ["75"]),
    ("x-cranes", ["Who directed the 1957 film 'The Cranes Are Flying'?",
                  "Кто снял фильм «Летят журавли» (1957)?", "1957年电影《雁南飞》的导演是谁？"],
     ["kalatozov", "калатозов", "卡拉托佐夫"]),
    ("x-challenger", ["What is the deepest known point of the Mariana Trench called?",
                      "Как называется самая глубокая точка Марианской впадины?",
                      "马里亚纳海沟已知最深点叫什么？"], ["challenger", "челленджер", "挑战者"]),
    ("x-myers", ["What is the name of git's default diff algorithm?",
                 "Как называется алгоритм diff, который git использует по умолчанию?",
                 "git 默认使用的 diff 算法叫什么？"], ["myers", "майерс", "迈尔斯"]),
]

# Writing a function against hidden tests (EvalPlus-style). Reference solutions are checked in verify.py.
CODE = [
    {"id": "p-overlap", "func": "overlap_minutes",
     "prompt": "Write a Python function `overlap_minutes(meetings)` that takes a list of (start, end) tuples of 'HH:MM' strings on the same day and returns the total number of minutes during which at least two meetings overlap. Meetings that only touch (one ends when the next starts) don't overlap.",
     "tests": """assert overlap_minutes([]) == 0
assert overlap_minutes([("09:00", "10:00")]) == 0
assert overlap_minutes([("09:00", "10:00"), ("09:30", "11:00")]) == 30
assert overlap_minutes([("09:00", "12:00"), ("10:00", "11:00"), ("10:30", "13:00")]) == 120
assert overlap_minutes([("09:00", "10:00"), ("10:00", "11:00")]) == 0
assert overlap_minutes([("08:00", "09:00"), ("08:00", "09:00")]) == 60
assert overlap_minutes([("13:00", "14:00"), ("08:00", "08:30"), ("13:30", "15:00"), ("14:30", "16:00")]) == 60""",
     "ref": """def overlap_minutes(meetings):
    ev = []
    for s, e in meetings:
        a = int(s[:2]) * 60 + int(s[3:]); b = int(e[:2]) * 60 + int(e[3:])
        ev += [(a, 1), (b, -1)]
    ev.sort(key=lambda x: (x[0], x[1]))
    total, depth, last = 0, 0, None
    for t, d in ev:
        if depth >= 2 and last is not None: total += t - last
        depth += d; last = t
    return total"""},
    {"id": "p-duration", "func": "parse_duration",
     "prompt": "Write a Python function `parse_duration(s)` that converts strings like '1h30m15s', '45m', '2h' or '90s' into a number of seconds. Units are h, m and s; each may appear at most once, in that order (h before m before s), with a non-negative integer before it; at least one unit is required. Raise ValueError for anything else (empty string, unknown unit, wrong order, repeated unit, missing number).",
     "tests": """assert parse_duration("1h30m15s") == 5415
assert parse_duration("45m") == 2700
assert parse_duration("2h") == 7200
assert parse_duration("90s") == 90
assert parse_duration("0h5m") == 300
for bad in ["", "1x", "5m1h", "1h1h", "h", "1.5h", "10", "-3s"]:
    try:
        parse_duration(bad)
    except ValueError:
        pass
    else:
        raise AssertionError(bad)""",
     "ref": """import re
def parse_duration(s):
    m = re.fullmatch(r'(?:(\\d+)h)?(?:(\\d+)m)?(?:(\\d+)s)?', s)
    if not s or not m or not any(m.groups()): raise ValueError(s)
    h, mi, se = (int(g) if g else 0 for g in m.groups())
    return h * 3600 + mi * 60 + se"""},
    {"id": "p-rle", "func": "rle_min3",
     "prompt": "Write a Python function `rle_min3(s)` that run-length encodes a string, but only runs of 3 or more identical characters: such a run becomes the count followed by the character; shorter runs stay as they are. Example: 'aaabcc' -> '3abcc'.",
     "tests": """assert rle_min3("aaabcc") == "3abcc"
assert rle_min3("") == ""
assert rle_min3("aaaa") == "4a"
assert rle_min3("aabbb") == "aa3b"
assert rle_min3("abc") == "abc"
assert rle_min3("aaabaaa") == "3ab3a"
assert rle_min3("z" * 12) == "12z"
""",
     "ref": """def rle_min3(s):
    out, i = [], 0
    while i < len(s):
        j = i
        while j < len(s) and s[j] == s[i]: j += 1
        n = j - i
        out.append(f"{n}{s[i]}" if n >= 3 else s[i] * n); i = j
    return "".join(out)"""},
    {"id": "p-rotate", "func": "rotate_cw",
     "prompt": "Write a Python function `rotate_cw(matrix)` that returns a new matrix (list of lists) rotated 90 degrees clockwise. The matrix may be non-square or empty.",
     "tests": """assert rotate_cw([[1, 2, 3], [4, 5, 6]]) == [[4, 1], [5, 2], [6, 3]]
assert rotate_cw([]) == []
assert rotate_cw([[1]]) == [[1]]
assert rotate_cw([[1, 2], [3, 4]]) == [[3, 1], [4, 2]]
assert rotate_cw([[1], [2], [3]]) == [[3, 2, 1]]""",
     "ref": """def rotate_cw(matrix):
    return [list(r) for r in zip(*matrix[::-1])] if matrix else []"""},
    {"id": "p-semver", "func": "compare_versions",
     "prompt": "Write a Python function `compare_versions(a, b)` that compares two Semantic Versioning 2.0.0 strings (MAJOR.MINOR.PATCH with an optional '-prerelease' part; no build metadata) and returns -1, 0 or 1. Follow SemVer precedence rules exactly, including for pre-release identifiers.",
     "tests": """assert compare_versions("1.10.0", "1.9.3") == 1
assert compare_versions("2.0.0", "2.0.0") == 0
assert compare_versions("1.0.0-rc.1", "1.0.0") == -1
assert compare_versions("1.0.0-alpha", "1.0.0-alpha.1") == -1
assert compare_versions("1.0.0-alpha.1", "1.0.0-alpha.beta") == -1
assert compare_versions("1.0.0-alpha.beta", "1.0.0-beta") == -1
assert compare_versions("1.0.0-beta.2", "1.0.0-beta.11") == -1
assert compare_versions("1.0.0-rc.1", "1.0.0-beta.11") == 1
assert compare_versions("0.9.9", "1.0.0-alpha") == -1""",
     "ref": """def compare_versions(a, b):
    def key(v):
        core, _, pre = v.partition('-')
        nums = tuple(int(x) for x in core.split('.'))
        if not pre: return (nums, 1, ())
        ids = tuple((0, int(p), '') if p.isdigit() else (1, 0, p) for p in pre.split('.'))
        return (nums, 0, ids)
    ka, kb = key(a), key(b)
    return (ka > kb) - (ka < kb)"""},
    {"id": "p-kdistinct", "func": "longest_k_distinct",
     "prompt": "Write a Python function `longest_k_distinct(s, k)` that returns the length of the longest substring of s that contains at most k distinct characters.",
     "tests": """assert longest_k_distinct("eceba", 2) == 3
assert longest_k_distinct("aa", 1) == 2
assert longest_k_distinct("", 3) == 0
assert longest_k_distinct("abc", 0) == 0
assert longest_k_distinct("abaccc", 2) == 4
assert longest_k_distinct("abcabcbb", 3) == 8""",
     "ref": """def longest_k_distinct(s, k):
    from collections import Counter
    c, best, i = Counter(), 0, 0
    for j, ch in enumerate(s):
        c[ch] += 1
        while len(c) > k:
            c[s[i]] -= 1
            if c[s[i]] == 0: del c[s[i]]
            i += 1
        best = max(best, j - i + 1)
    return best"""},
]

CODE += [
    {"id": "p-csv", "func": "parse_csv_line",
     "prompt": "Write a Python function `parse_csv_line(line)` that splits one CSV line into a list of fields without using the csv module. Fields are separated by commas; a field may be enclosed in double quotes, in which case it can contain commas, and a doubled quote (\"\") inside a quoted field stands for one quote character. Surrounding quotes are removed. An empty line gives [''].",
     "tests": '''assert parse_csv_line('a,b,c') == ['a', 'b', 'c']
assert parse_csv_line('') == ['']
assert parse_csv_line('a,,c') == ['a', '', 'c']
assert parse_csv_line('"x, y",z') == ['x, y', 'z']
assert parse_csv_line('"say ""hi""",2') == ['say "hi"', '2']
assert parse_csv_line('1,"",3') == ['1', '', '3']
assert parse_csv_line('a,') == ['a', '']
assert parse_csv_line('"a,b","c""d"') == ['a,b', 'c"d']
''',
     "ref": """def parse_csv_line(line):
    out, cur, i, q = [], [], 0, False
    while i < len(line):
        ch = line[i]
        if q:
            if ch == '"' and i + 1 < len(line) and line[i + 1] == '"': cur.append('"'); i += 1
            elif ch == '"': q = False
            else: cur.append(ch)
        elif ch == '"': q = True
        elif ch == ',': out.append(''.join(cur)); cur = []
        else: cur.append(ch)
        i += 1
    out.append(''.join(cur))
    return out"""},
    {"id": "p-brackets", "func": "first_bracket_error",
     "prompt": "Write a Python function `first_bracket_error(s)` that checks the brackets (), [] and {} in s (other characters are ignored). Return the index of the first character where the bracket structure breaks: a closing bracket that doesn't match the most recent open one, or a closing bracket with nothing open. If all closing brackets are fine but some brackets stay open, return the index of the earliest bracket that is never closed. If everything is balanced, return -1.",
     "tests": """assert first_bracket_error("") == -1
assert first_bracket_error("a(b)[c]{d}") == -1
assert first_bracket_error("(]") == 1
assert first_bracket_error(")") == 0
assert first_bracket_error("((") == 0
assert first_bracket_error("([)]") == 2
assert first_bracket_error("x{[()]}(") == 7
assert first_bracket_error("(a[b]c") == 0
""",
     "ref": """def first_bracket_error(s):
    pairs, stack = {')': '(', ']': '[', '}': '{'}, []
    for i, ch in enumerate(s):
        if ch in '([{': stack.append((ch, i))
        elif ch in pairs:
            if not stack or stack[-1][0] != pairs[ch]: return i
            stack.pop()
    return stack[0][1] if stack else -1"""},
]

# Creative writing: constraints checked by code (keeps the jury from rewarding length) + pairwise jury vs Opus.
CREATIVE = [
    ("cw-lighthouse", "Write a 6-line poem with the rhyme scheme AABBCC about a lighthouse keeper who can't sleep. It must contain the word 'salt'. Output only the poem.",
     [("lines", 6), ("contains", "salt")]),
    ("cw-ru-twist", "Напиши микрорассказ на русском языке (120–160 слов) во втором лице («ты»), с неожиданной развязкой в последней фразе. Выведи только текст рассказа.",
     [("script", "cyrillic", 0.9), ("word_range", 120, 160)]),
    ("cw-tea", "Write a witty product description (at most 80 words) for a fictional tea called 'Midnight Ledger'. No exclamation marks. Output only the description.",
     [("max_words", 80), ("no_char", "!")]),
    ("cw-secret", "Write a dialogue of exactly 8 lines between two siblings, where it becomes clear that one of them sold the family piano, without anyone saying so directly. Format each line as 'Name: text'. Output only the dialogue.",
     [("lines", 8), ("lines_match", r"^[^:]{1,20}: .+")]),
]
