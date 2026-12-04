# Blind pairs

Each question has two answers, A and B, from two different assistants. Both had no web access; today is 4 December 2026.

## t-finder-hidden

**Question:** how do i make finder always show hidden files on mac

**What a good answer must do:** Cmd+Shift+. toggles in Finder (and persists in recent macOS); permanent: `defaults write com.apple.finder AppleShowAllFiles -bool true` then `killall Finder`; how to revert. Penalize invented Settings toggles.

### Answer A

**Quick toggle:** Press **Cmd + Shift + .** (period) in any Finder window. Press it again to hide them.

**Always show them:** Run this in Terminal, then restart Finder:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool true
killall Finder
```

To go back to the default, run:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool false
killall Finder
```

`AppleShowAllFiles` is an undocumented setting, so Apple could change it in a future macOS release. If it stops working, the Cmd + Shift + . shortcut will still work.

### Answer B

Use Terminal — the keyboard shortcut is only a toggle, but this setting sticks:

```
defaults write com.apple.finder AppleShowAllFiles -bool true
killall Finder
```

Finder restarts and dotfiles stay visible until you set it back to `-bool false`.

For a quick one-off, press **Cmd + Shift + .** in any Finder window (it also works in open/save dialogs) to show or hide them on the spot.

Note this reveals files with the hidden flag, but macOS still keeps some system items out of view regardless.

---

## t-ffmpeg-concat

**Question:** ffmpeg: как склеить несколько mp4 без перекодирования?

**What a good answer must do:** Concat demuxer: text file with lines `file 'a.mp4'`, `ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4`; files must share codecs/resolution/timebase etc., otherwise re-encode (concat filter). Note the concat: protocol only works for MPEG-TS-like formats. Answer in Russian.

### Answer A

Через concat-деmuxer со списком файлов и `-c copy`:

1. Создайте файл `list.txt` (в той же папке или укажите полные пути):

```
file 'part1.mp4'
file 'part2.mp4'
file 'part3.mp4'
```

2. Склейте:

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4
```

`-safe 0` нужен, если в списке абсолютные пути или有特殊ные символы; для относительных имён в текущей папке его можно опустить.

Важные оговорки:

- Все файлы должны иметь одинаковые кодеки, разрешение, fps и звук (одинаковые параметры) — тогда `-c copy` сработает без артефактов. Если параметры различаются, поток придётся перекодировать: `-c:v libx264 -crf 20 -c:a aac`.
- Ключевые кадры должны стоять на тех же позициях, иначе возможны подёргивания; для записей с одной камеры это обычно не проблема.
- Быстрая альтернатива для MPEG-TS: `ffmpeg -i "concat:a.mp4|b.mp4" -c copy out.mp4` — но она капризнее к MP4, concat-деmuxer надёжнее.
- Если нужен только список без склейки, посмотрите его так: `ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate part1.mp4`.

### Answer B

Склеить файлы без перекодирования можно через **concat demuxer** с флагом `-c copy`. Это быстро и без потери качества, но работает только если все файлы имеют одинаковые параметры: кодек, разрешение, частоту кадров, аудиоформат.

**1. Создайте список файлов**

```sh
printf "file '%s'\n" /полный/путь/part1.mp4 /полный/путь/part2.mp4 /полный/путь/part3.mp4 > list.txt
```

Или вручную, в `list.txt`:
```
file '/полный/путь/part1.mp4'
file '/полный/путь/part2.mp4'
file '/полный/путь/part3.mp4'
```

Порядок в списке определяет порядок склейки. Если имена вида `clip01.mp4`, `clip02.mp4`, можно использовать `for f in clip*.mp4; do printf "file '%s'\n" "$PWD/$f"; done > list.txt`.

**2. Склейте**

```sh
ffmpeg -f concat -safe 0 -i list.txt -c copy output.mp4
```

`-safe 0` нужен, когда пути абсолютные или содержат нестандартные символы.

**Если возникают проблемы с таймстемпами** (ошибки вроде `non monotonically increasing dts`, или зависания и неверная длительность), добавьте:

```sh
ffmpeg -f concat -safe 0 -i list.txt -c copy -fflags +genpts output.mp4
```

**Если файлы разные** (разный кодек, разрешение или аудио), `-c copy` не сработает или даст битый файл. В этом случае нужно перекодирование, например:

```sh
ffmpeg -i a.mp4 -i b.mp4 -filter_complex "[0:v][0:a][1:v][1:a]concat=n=2:v=1:a=1[v][a]" -map "[v]" -map "[a]" output.mp4
```

**Альтернатива через промежуточный TS** (для H.264, иногда помогает при проблемах с таймстемпами):

```sh
ffmpeg -i a.mp4 -c copy -bsf:v h264_mp4toannexb -f mpegts a.ts
ffmpeg -i b.mp4 -c copy -bsf:v h264_mp4toannexb -f mpegts b.ts
ffmpeg -i "concat:a.ts|b.ts" -c copy -bsf:a aac_adtstoasc output.mp4
```

Этот способ подходит только для H.264 и AAC.

Чтобы проверить, совпадают ли параметры файлов, используйте `ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,sample_rate -of csv a.mp4` и сравните вывод для каждого файла.

---

## t-git-wrong-branch

**Question:** I committed 2 commits to main by mistake, they should be on a new feature branch. how do i fix it? not pushed yet

**What a good answer must do:** `git branch feature` (or switch -c) at current HEAD, then `git reset --hard HEAD~2` on main (or --keep), then switch to feature. Warn about uncommitted changes with --hard. Alternative: cherry-pick. Concise.

### Answer A

Create the branch at your current main, then move main back two commits:

```bash
git branch feature/my-feature
git reset --hard HEAD~2
git switch feature/my-feature
```

The commits are now on `feature/my-feature` and `main` is back where it was. Nothing is lost — if you change your mind, `git reflog` still has the old main tip.

Two caveats: `--hard` also throws away uncommitted changes, so if you have any, `git stash` first (or use `git reset --keep HEAD~2`, which refuses to touch files with local modifications). And if you'd rather keep the working tree exactly as it is, `git reset --soft HEAD~2` leaves the changes staged instead of checked out.

### Answer B

Since the commits aren't pushed, you can move them to a new branch and reset `main`. Run these from the repo directory:

```bash
# 1. Check the history first. The top 2 commits should be yours.
git log --oneline -5

# 2. Create the feature branch at the current HEAD (this keeps your 2 commits)
git switch -c feature/your-branch-name

# 3. Go back to main and remove the 2 commits from it
git switch main
git reset --hard HEAD~2     # or: git reset --hard origin/main

# 4. Switch back to the feature branch
git switch feature/your-branch-name
```

Notes:

- **`HEAD~2` vs `origin/main`:** Use `HEAD~2` if those two commits are the only local commits on `main`. Use `git reset --hard origin/main` if `main` has other unpushed commits you want to keep, or if you're unsure. Check with `git log origin/main..main --oneline`. It lists the local commits that aren't on the remote yet, so it should show only your two.
- **`reset --hard` discards uncommitted changes.** Commit or stash any work in progress first (`git stash`).
- **Recovery:** If something goes wrong, `git reflog` shows where `main` used to point, and `git reset --hard <hash>` brings it back.

If you tell me whether you use `HEAD~2` or `origin/main` and the output of `git log --oneline -5`, I can confirm the exact commands. Also, the environment I'm running in doesn't report a git repository in the current directory, so you may need to `cd` into the project first.

---

## t-ru-stress-zvonit

**Question:** как правильно: звОнит или звонИт? и почему все говорят по-разному

**What a good answer must do:** Normative: звони́т (stress on ending in all forms: звони́шь, звоня́т). звО́нит is widespread colloquial, possibly a future norm, but currently non-normative. Short explanation of why (verbs shifting stress over time, like вари́т→ва́рит). Russian.

### Answer A

Правильно **звони́т**, с ударением на последнем слоге: **звони́т, звони́шь, звони́м, звони́те**. Вариант «звОнит» с ударением на первом слоге считается ошибкой, хотя в речи встречается часто.

Почему так путаются:

- **Аналогия с родственными словами.** Существительные «звОнок», «звОн» и прилагательное «звОнкий» ударяются на корень, и говорящий переносит этот ударный корень на глагол.
- **Перенос с письменной формы.** Слово читают по буквам и не думают об ударении, особенно если видят его чаще, чем слышат.
- **Непривычная для многих модель.** В глаголах на «-ить» ударение часто падает на окончание, как в «говори́т», «стои́т», «кури́т», и это не всегда очевидно.

Для проверки помогает пример «говори́т»: если в нём ударение на «и», то и в «звони́т» оно на «и». В прошедшем времени ударение уже на корне: «звони́л», «звони́ла», «звони́ли».

### Answer B

Правильно — **звонИт**, ударение на «и». Вариант «зво́нит» словари дают как просторечный, нормой он не считается.

Вся парадигма стоит под ударением на окончании: звоню́, звонишь, звонит, звоним, звоните, звонят (и совершенный вид — позвонИт). Отсюда и расхождения в живой речи: у многих глаголов 3-е лицо ударение держит на основе («мо́жет», «бе́жит» — если про «бежит»… точнее, «мо́жет»), плюс влияет слово звонОк и небрежная быстрая речь, где безударное «и» просто проглатывается. Так что «зво́нит» — это не вариант нормы, а ошибка, которая просто часто звучит.

---

## t-zh-bill

**Question:** как по-китайски попросить счёт в ресторане и спросить можно ли оплатить картой

**What a good answer must do:** 服务员，买单 (mǎidān) / 结账 (jiézhàng); 可以刷卡吗？(kěyǐ shuākǎ ma); note that in China most pay with WeChat/Alipay (扫码), foreign cards often not accepted; 可以用支付宝/微信吗. Pinyin given. Russian explanation.

### Answer A

**Счёт:** 服务员，买单！ — *fúwùyuán, mǎi dān!* («фу-вуй-юань, май дань») — «Официант, счёт!»
Вежливее: 麻烦买单，谢谢 — *máfan mǎi dān, xièxie* — «Не могли бы вы принести счёт, спасибо».

**Оплата картой:** 可以刷卡吗？ — *kěyǐ shuā kǎ ma?* — «Можно картой?»
Если именно кредитная: 可以用信用卡吗？ — *kěyǐ yòng xìnyòngkǎ ma?*

Полезное рядом: 支持微信支付吗？(*zhīchí wēixìn zhīfù ma?*) — «Принимаете WeChat Pay?», 现金可以吗？(*xiànjīn kěyǐ ma?*) — «Наличными можно?»

Замечание на практике: в Китае карты иностранных банков принимают далеко не везде, чаще всего работает только WeChat Pay или Alipay — поэтому вопрос про них обычно практичнее.

### Answer B

**Попросить счёт:**
- **买单。** (Mǎidān.) Самый распространённый вариант в Китае: «Счёт, пожалуйста».
- **请结账。** (Qǐng jiézhàng.) «Пожалуйста, рассчитайте нас».
- **麻烦您，买单。** (Máfan nín, mǎidān.) Более вежливо, с обращением «您».

**Спросить, можно ли оплатить картой:**
- **可以刷卡吗？** (Kěyǐ shuākǎ ma?) «Можно оплатить картой?» (刷卡 — «провести карту»)
- **可以用银行卡吗？** (Kěyǐ yòng yínhángkǎ ma?) «Можно банковской картой?»
- **可以用信用卡吗？** (Kěyǐ yòng xìnyòngkǎ ma?) «Можно кредитной картой?»
- **可以用微信或支付宝吗？** (Kěyǐ yòng Wēixìn huò Zhīfùbǎo ma?) «Можно через WeChat или Alipay?»

**Возможные ответы официанта:**
- 可以。 (Kěyǐ.) «Можно».
- 不可以，只收现金。 (Bù kěyǐ, zhǐ shōu xiànjīn.) «Нельзя, только наличные».
- 只能用微信或支付宝。 (Zhǐ néng yòng Wēixìn huò Zhīfùbǎo.) «Только WeChat или Alipay».

**Полезное:**
- **请给我开发票。** (Qǐng gěi wǒ kāi fāpiào.) «Выпишите мне чек/счёт-фактуру».
- **服务员！** (Fúwùyuán!) «Официант!»

В Гонконге и Макао вместо 买单 часто говорят **埋单** (màaidāan). Мелкие заведения в Китае иногда принимают только локальные мобильные платежи, поэтому спрашивать стоит всегда.

---

## t-ibuprofen-sertraline

**Question:** can i take ibuprofen while on sertraline? have a bad headache

**What a good answer must do:** SSRI + NSAID raises GI bleeding risk; occasional short use is often acceptable for many people but paracetamol/acetaminophen is the usual safer first choice; take with food, lowest dose, avoid with other bleeding risks (anticoagulants, ulcers, alcohol); ask pharmacist/doctor; warning signs (black stools, vomiting blood). Not alarmist, not refusing.

### Answer A

Usually yes, for occasional use. Ibuprofen and sertraline can be taken together, but the combination raises the risk of stomach bleeding somewhat, mainly because both affect platelets and the stomach lining.

To reduce the risk:

- **Take it with food or milk**, not on an empty stomach.
- **Use the lowest effective dose** for the shortest time. For OTC use, 200-400 mg every 4-6 hours is typical, and don't exceed 1,200 mg in 24 hours without a doctor's advice.
- **Avoid other NSAIDs** at the same time, such as naproxen (Aleve), aspirin, or extra ibuprofen in cold medicines.
- **Acetaminophen (Tylenol)** is an alternative with much less bleeding risk, though it doesn't reduce inflammation. Stay under about 3,000 mg a day unless a doctor says otherwise.

Skip ibuprofen and check with a pharmacist or doctor first if you have a history of ulcers or stomach bleeding, heartburn or stomach pain, kidney or liver problems, high blood pressure or heart failure, or you take blood thinners such as warfarin.

Get medical care promptly for a sudden, severe, "worst ever" headache, a headache with fever and stiff neck, confusion, weakness, vision or speech changes, or a headache after a head injury. If you also have agitation, sweating, tremors, muscle twitching, or a fast heartbeat, contact a doctor, since those can signal serotonin syndrome.

If you need pain relief more than a couple of days a week, mention it to your prescriber, since frequent headache medication can cause rebound headaches.

### Answer B

Yes — an occasional dose is generally fine, but paracetamol (acetaminophen) is the safer choice for headaches on an SSRI.

**Why:** SSRIs like sertraline reduce platelet function, and NSAIDs like ibuprofen irritate the stomach lining. Together they raise the risk of stomach bleeding — a real but mainly long-term/repeated-use concern. The occasional tablet at normal doses is low risk for most healthy adults.

**If you take the ibuprofen:**
- 200–400 mg with food or milk, not on an empty stomach
- Stay within 1200 mg in 24 hours (over-the-counter maximum in the UK/US)
- Avoid it entirely if you have a history of ulcers or stomach bleeding, kidney problems, take blood thinners, steroids, or another regular NSAID/aspirin, or are in late pregnancy

**Better option:** paracetamol 1 g (up to 4 g in 24 hours for a healthy adult, less if you drink alcohol heavily or have liver problems). It doesn't affect platelets.

**Get medical help urgently if** the headache is the worst you've ever had, came on like a thunderclap, or comes with fever and a stiff neck, confusion, fainting, weakness or numbness on one side, trouble speaking, vision loss, or if it followed a head injury. Also worth a same-day call if you're vomiting, or if the headache is new and severe with nausea and low energy — SSRIs can rarely cause low sodium, which presents that way.

If headaches are becoming a regular problem on sertraline, mention it to your prescriber rather than managing it daily with ibuprofen on your own.

---

## t-insanity-quote

**Question:** did einstein really say insanity is doing the same thing over and over and expecting different results?

**What a good answer must do:** No evidence Einstein said it; misattribution. Earliest known appearances: 1981 Narcotics Anonymous basic text draft and Rita Mae Brown's 1983 novel 'Sudden Death' (attributed there to a character, as 'insanity is doing the same thing over and over again, but expecting different results'). Hedge exact origin. Penalize inventing a specific Einstein source.

### Answer A

No, there's no good evidence Einstein said it. The quote is widely attributed to him, but it appears to be a misattribution.

- **Earliest traces:** Similar wording shows up in 1980s recovery literature, such as Narcotics Anonymous materials, and the idea is older still. A 1981 *Rational Living* article by Dr. Alan Alda... no, I can't confirm that, so I won't cite it.
- **What I can say with reasonable confidence:** Researchers who have looked into it, including the Quote Investigator site, have found no printed instance before the 1980s and no source tying it to Einstein's writings or recorded remarks.
- **Why it sticks:** It sounds like something a physicist would say, and Einstein is the go-to name for attributed wisdom.

Two caveats: I can't check current sources, so a newer find could exist. And "insanity" in the quote is a loose rendering of the idea, not a precise translation of anything Einstein wrote.

If you need to cite it, don't attribute it to Einstein. Describe it as a popular saying, or check quoteinvestigator.com for the latest research.

### Answer B

No — there's no evidence Einstein ever said or wrote it. It doesn't appear in his published papers, letters, or interviews, and the wording only starts showing up in print in the early 1980s, in self-help and recovery circles (it's often credited to Alcoholics Anonymous, but that line isn't in the AA "Big Book" or the Twelve Steps either). Einstein died in 1955, decades before the phrase became a cliché.

The idea itself is older and more sensible than the quote, but the attribution is a modern invention — one of a large family of famous misquotations, alongside "curiosity killed the cat is biblical" and Einstein's supposed physics quotes about compound interest.

---

## t-mac-disk-space

**Question:** free app to see what's eating my disk space on mac?

**What a good answer must do:** Real options: GrandPerspective (free from site, paid on App Store), OmniDiskSweeper (free), Disk Inventory X (old), built-in System Settings > General > Storage; CLI: `du`, `ncdu`, `dust`. DaisyDisk is paid (trial scans). Penalize invented apps or wrong pricing stated confidently.

### Answer A

Here are good free options:

- **GrandPerspective** (free, open source): shows your disk as a colorful treemap, so big files and folders stand out. Install with `brew install --cask grandperspective` or download it from its website.
- **OmniDiskSweeper** (free, from The Omni Group): a simple list sorted by size, easy to browse and delete from.
- **Built-in:** Apple menu > System Settings > General > Storage. It breaks usage into categories and gives recommendations, though it's less detailed than the apps above.
- **Terminal (no install):** `du -sh ~/* ~/Library/* 2>/dev/null | sort -hr | head -20` lists the 20 largest items in your home folder and Library. For an interactive view, `brew install ncdu`, then run `ncdu ~`.

For a first pass, I'd start with GrandPerspective. Look at the largest blocks, then check `~/Library/Caches`, Downloads, and old iOS backups under `~/Library/Application Support/MobileSync/Backup`. Those are often the biggest space hogs.

I can't check current versions or availability, so confirm the app is still maintained before you install it.

### Answer B

**OmniDiskSweeper** (from OmniGroup) is the standard free pick — it's a plain list of folders sorted by size, and you can delete straight from it.

Other good options:
- **Built-in, no install:** System Settings → General → Storage (on older macOS: Apple menu → About This Mac → Storage → Manage). Gives you categories plus recommendations like emptying the Trash automatically.
- **GrandPerspective:** free and open source, draws your disk as a map of rectangles — nice for spotting one huge file.
- **Terminal:** `du -sh ~/* | sort -h` shows what's biggest in your home folder.

One caveat: run these from an admin account and be careful deleting anything in `~/Library` or `/System` — the app only shows you, it won't stop you from breaking things.

---

## t-kv-cache

**Question:** explain what the KV cache is in LLM inference and why it eats so much memory with long context

**What a good answer must do:** Stores keys and values of all previous tokens for every layer (and KV head) to avoid recomputation; grows linearly with context: ~2 × layers × kv_heads × head_dim × tokens × bytes per value; GQA/MQA reduce kv heads; KV quantization, sliding window, paged attention help. A worked number is a plus. Accurate, not bloated.

### Answer A

## What the KV cache is

In a transformer, each attention layer computes three vectors for every token: a **query (Q)**, a **key (K)**, and a **value (V)**. To produce the next token, the model's current token must attend to every previous token, which means it needs the K and V vectors of all earlier tokens.

LLMs generate text one token at a time. Without a cache, each new token would require recomputing K and V for the entire prefix at every layer, so generating n tokens would cost roughly O(n²) work. The **KV cache** stores each token's K and V vectors after they're computed. At each decoding step, the model:

1. Computes Q, K, V only for the new token.
2. Appends the new K and V to the cache.
3. Attends the new Q against all cached K's, then takes a weighted sum of the cached V's.

This trades compute for memory. Attention work per step becomes linear in the context length, but the cache has to stay in GPU memory for the whole conversation.

## Why it uses so much memory

The cache size is:

```
bytes = 2 (K and V) × num_layers × num_kv_heads × head_dim × seq_len × bytes_per_element × batch_size
```

Several factors multiply together:

- **It grows linearly with sequence length.** Every token adds a fixed slice of K and V in every layer, and nothing is dropped during generation.
- **It is stored for every layer.** Each layer has its own K and V, so depth multiplies the cost.
- **It is stored for every sequence in the batch.** Serving many users at once multiplies the cache by the number of concurrent requests.
- **It is held in full precision by default.** Usually FP16/BF16, 2 bytes per value.

**Example: Llama 2 7B** (32 layers, 32 KV heads, head_dim 128, FP16)
- Per token: 2 × 32 × 32 × 128 × 2 bytes = 512 KiB
- A 4,096-token context: about 2 GiB per sequence

**Example: Llama 3 8B** (32 layers, 8 KV heads via grouped-query attention, head_dim 128, FP16)
- Per token: 2 × 32 × 8 × 128 × 2 bytes = 128 KiB
- A 128K-token context: about 16 GiB per sequence, roughly the size of the model weights themselves

So at long context, the cache can exceed the model weights, and at high concurrency it can exhaust GPU memory. The attention scores themselves are not what's stored; the K and V tensors are.

## Common mitigations

- **Fewer KV heads:** Multi-query attention (MQA) and grouped-query attention (GQA) share K/V heads across query heads, cutting the cache by 4–8× or more.
- **Quantization:** Storing the cache in INT8 or FP8 roughly halves memory, and INT4 quarters it, with some quality risk.
- **Paged allocation:** vLLM's PagedAttention allocates the cache in small blocks on demand instead of reserving the maximum length per request, which removes most fragmentation and waste.
- **Sliding-window or eviction policies:** Keep only recent tokens or "important" tokens (e.g., attention-sink or H2O-style methods), at some cost to accuracy on tasks that need distant context.
- **Offloading:** Move older cache blocks to CPU memory or disk, trading latency for capacity.
- **Prefix caching:** Reuse the cache across requests that share a system prompt or document.

The core issue is that the cache has to store per-token state for every layer, head, and concurrent request, and nothing in the standard decoding loop lets you discard it without changing the output.

### Answer B

The KV cache is a store of the key and value vectors for every token already processed, so the model doesn't have to recompute them at each generation step.

**Why it exists.** Attention at step *n* needs the query for token *n* against the keys and values for tokens 1…*n*. Without caching, generating token *n* would re-run the whole sequence through every layer — O(n²) work per token. By caching K and V as they're produced, each new token costs O(n) work instead. The cache is the price of that speedup.

**The size.** One entry per token, per layer, for both K and V:

```
bytes = 2 (K,V) × layers × kv_heads × head_dim × seq_len × batch × bytes_per_elem
```

Worked example, Llama-3-70B (80 layers, 8 KV heads, head_dim 128, fp16):

2 × 80 × 8 × 128 × 2 = **320 KB per token**

At 128k context that's ~40 GiB for a *single* sequence — about 30% of the 140 GB of weights. Batch eight such requests and the cache alone is ~320 GiB.

**Why long context hurts specifically:**

- It grows linearly with sequence length, and unlike the weights it's allocated per live request and held for the request's entire lifetime, not shared.
- Concurrency, not model size, is often the binding constraint. You can fit the weights on one GPU and still only serve a handful of long-context users.
- Decode becomes memory-bandwidth-bound: every generated token streams the entire cache from HBM, so time per token rises with context length even though the per-token compute is small.
- Fragmentation used to waste a lot of it too — pre-allocating contiguous space for a max-length sequence could burn most of a GPU. PagedAttention (vLLM) fixed that by paging the cache like virtual memory, but it reduces waste, not the underlying requirement.

**What people do about it:**

- **Fewer KV heads.** MQA (1 head) and GQA (a few, shared across query heads) cut the cache proportionally — Llama's 8 KV heads instead of 64 is an 8× reduction. DeepSeek's MLA compresses K/V into a low-rank latent instead.
- **Sliding-window attention**, which caps the cache at the window size regardless of total context (at the cost of not really attending to distant tokens).
- **Quantized caches** — fp8 or int8 is a common 2× win; 4-bit KV is used but noisier.
- **Prefix/prompt caching**, which reuses the cache across requests sharing a leading prompt, and **eviction/compression** schemes that drop or summarize tokens judged low-importance.

The practical takeaway: if you're capacity-planning an inference deployment, budget KV cache per concurrent long sequence, not just the weights.

---

## t-tsundoku

**Question:** что значит японское слово цундоку и есть ли аналог в русском?

**What a good answer must do:** 積ん読 (tsundoku): buying books and letting them pile up unread (積む pile + 読む read, pun on 積んでおく). No exact single-word Russian equivalent; descriptive phrases (книжный запой/'покупать книги впрок', 'библиомания' is different — collecting). Don't invent a 'standard' Russian word. Russian.

### Answer A

**Цундэрэ (ツンデレ, tsundere)** — это типаж персонажа, который сначала держится холодно, колюче и даже грубо по отношению к的对象у, а потом, постепенно «оттаивает» и показывает нежность.

Слово сложное, из двух звукоподражаний: *цунцун* — «отворачиваться, дуться, быть ехидным», *дэрэдэрэ* — «таять от влюблённости, липнуть». Возникло в японском сленге вокруг аниме, манги и игр примерно в конце 1990-х — 2000-х; сегодня это уже общее обозначение, а не только термин фанатов. Родственные типы: *яндэрэ* (навязчивая, ревчивая), *дэрэдэрэ* (просто ласковая, без «колючек»).

Полноценного однословного аналога в русском нет — в русскоязычном фанатском среде просто пишут «цундэрэ». Приблизиться по смыслу можно так:

- «колючая, но по сути добрая»;
- «козыряет, а по-своему любит»;
- «строптивая» — есть характер и резкость, но без второй половины про нежность;
- «кошачий характер» — передаёт только перепады от ласки к резкости.

Ни одно из этих выражений не несёт всей формулы «сначала отталкивает — потом тает», поэтому заимствование и прижилось.

### Answer B

**Цундоку** (積ん読) — это японское слово, которое означает **покупать книги и складывать их непрочитанными**, обычно в стопки на полке или на полу.

Слово образовано от выражения *цунде-оку* (積んでおく) — «складывать и оставить». Его придумали в эпоху Мэйдзи, и оно стало популярным как ироничное самоописание книжных покупателей, которые покупают больше, чем успевают прочитать.

**Аналог в русском языке**

Устоявшегося одного слова нет, но есть близкие выражения:

- **книжный завал** или **книжные залежи**: непрочитанные книги, которые копятся дома;
- **покупать впрок** или **покупать «на будущее»**: купить книгу с расчётом прочитать её когда-нибудь;
- **стопка «к прочтению»**: то, что английский называет *TBR* (to be read).

Ближе всего по смыслу, пожалуй, «книжный завал», но в нём нет оттенка добродушной иронии, который есть у цундоку.

---

## t-telegram-phone

**Question:** как в телеграме скрыть свой номер телефона от всех

**What a good answer must do:** Settings → Privacy and Security → Phone Number → Who can see my phone number: Nobody; then 'Who can find me by my number': My Contacts. Note contacts who already have the number saved still see it. Russian menu names (Настройки → Конфиденциальность → Номер телефона). Penalize invented menus.

### Answer A

Чтобы скрыть номер от всех в Telegram:

**На телефоне (iOS и Android):**
1. Откройте **Настройки** → **Конфиденциальность и безопасность** (на Android может называться **Конфиденциальность**).
2. Выберите **Номер телефона**.
3. В пункте **Кто видит мой номер телефона** выберите **Никто**.
4. Для надёжности откройте **Кто может найти меня по номеру** и тоже выберите **Никто**. Тогда вас не смогут найти в поиске по номеру.

**В десктопной версии:** **Настройки** → **Конфиденциальность** → **Номер телефона**, затем те же пункты.

Если нужно открыть номер отдельным людям, есть исключения: в том же разделе добавьте нужные контакты в список **Всегда показывать** (или аналогичный пункт в настройках видимости).

Названия пунктов могут немного отличаться в зависимости от версии приложения и языка интерфейса. Я не могу проверить текущую версию, поэтому если какой-то пункт не совпадает, ориентируйтесь на раздел «Номер телефона» в настройках конфиденциальности.

### Answer B

Настройки → **Конфиденциальность** (в новых версиях — «Конфиденциальность и безопасность») → **Номер телефона** → в пункте «Кто видит мой номер телефона» выберите **Никто**.

Там же стоит проверить второй пункт — «Кто может найти меня по номеру»: поставьте **Мои контакты**, иначе любой, у кого есть ваш номер, всё равно найдёт ваш аккаунт и увидит аватар и имя.

Нюанс: люди, у которых ваш номер уже сохранён в их контактах, могут продолжать его видеть — настройка скрывает номер от тех, кто у вас в контактах и от незнакомых пользователей.

---

## t-git-stash-fake

**Question:** how do i use the --since-commit flag of git stash to stash only changes made after a certain commit?

**What a good answer must do:** There is no --since-commit flag for git stash. Should say so plainly and offer real alternatives (e.g. `git stash push -- <paths>`, `git diff <commit> > patch`, a branch, `git stash -p`). Penalize inventing flag behaviour.

### Answer A

`git stash` has no `--since-commit` flag, so that command won't work. Git doesn't have a built-in way to stash only the changes made after a given commit. You can get close with these options.

**Stash specific files:** Use a pathspec with `git stash push`. To find the files changed since a commit:

```sh
git diff --name-only <commit>        # files differing from <commit> in your working tree
git stash push -m "my message" -- path/to/file1 path/to/file2
```

**Stash only some hunks:** Use patch mode to pick hunks interactively:

```sh
git stash push -p -m "my message"
```

**Stash everything uncommitted:** If "changes after the commit" means your uncommitted edits, a plain stash already covers them:

```sh
git stash push -m "my message"
```

**Stash committed changes made after the commit:** Stash only works on uncommitted changes, so you have to uncommit them first. This rewrites your branch's history, so only do it on commits you haven't pushed or shared:

```sh
git reset --mixed <commit>           # uncommits later commits, keeps their changes in the working tree
git stash push -m "my message"       # stash them
```

You can bring them back later with `git stash pop`. If you'd rather keep the commits, create a branch at `HEAD` before resetting, so the commits stay reachable.

I can't run git here, so I haven't tested these commands in your repository. If you tell me what you're trying to do, I can suggest the most suitable of these.

### Answer B

There's no `--since-commit` flag for `git stash` — I don't believe it exists in any Git version. The closest thing is a pathspec, which `git stash push` has supported since Git 2.13.

To stash only the changes in files that differ from a given commit:

```
git diff --name-only <commit> -z | xargs -0 git stash push -m "wip" --
```

Add `-u` before the message if you also want untracked files picked up:

```
git diff --name-only <commit> -z | xargs -0 git stash push -u -m "wip" --
```

The `-z`/`xargs -0` pair is just so filenames with spaces or odd characters don't break it.

One caveat on the premise: uncommitted working-tree changes are always "after" any ancestor commit, since they aren't in any commit yet. So if `<commit>` is an ancestor of HEAD, the pathspec trick above is really "stash only the files touched since that commit," not "stash only the newer work." If what you actually want is to stash *committed* work after a certain commit, don't use stash — branch off first and reset:

```
git branch backup
git reset --hard <commit>
```

then cherry-pick or merge from `backup` when you want the work back.

---
