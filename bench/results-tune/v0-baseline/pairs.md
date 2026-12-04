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

## The permanent setting (Terminal)

Open Terminal and run:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool true
killall Finder
```

Finder restarts and hidden files (dotfiles like `.zshrc`, `.DS_Store`, `.git`, plus anything with the hidden flag) become visible everywhere — in Finder windows and in Open/Save dialogs.

To turn it back off:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool false
killall Finder
```

If the change doesn't seem to take effect immediately, log out and back in.

## The quick toggle (no Terminal)

Press **⌘ Command + Shift + . (period)** in any Finder window or file dialog. This toggles hidden files on/off instantly, and the state is remembered. It's available from macOS Sierra (10.12.4) onward, so it works on any modern Mac.

## Notes and caveats

- The two methods are linked: the ⌘⇧. shortcut flips the same `AppleShowAllFiles` preference, so whichever you use last is the state that sticks.
- This reveals files marked hidden, but it doesn't bypass permissions or SIP. You'll see things like `/usr`, `/etc`, `/var` in the root folder, but the system will still block edits to protected paths.
- Some app-specific hidden items (e.g. inside package contents, or files an app deliberately hides via its own API) may still not appear.
- To hide or unhide an individual file/folder from the command line: `chflags hidden path` and `chflags nohidden path`.
- I'm fairly confident this still works on current macOS releases, but Apple has occasionally shifted Finder behavior between versions — if the `defaults` write ever stops having an effect, the ⌘⇧. shortcut is the reliable fallback.

---

## t-ffmpeg-concat

**Question:** ffmpeg: как склеить несколько mp4 без перекодирования?

**What a good answer must do:** Concat demuxer: text file with lines `file 'a.mp4'`, `ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4`; files must share codecs/resolution/timebase etc., otherwise re-encode (concat filter). Note the concat: protocol only works for MPEG-TS-like formats. Answer in Russian.

### Answer A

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

### Answer B

## Короткий ответ

Через **concat demuxer** + `-c copy`:

**1. Создайте файл `list.txt`** в той же папке, где лежат видео:

```
file '1.mp4'
file '2.mp4'
file '3.mp4'
```

Важно: кавычки обязательны, по одной файлу на строку, регистр `file` (не `FILE`).

**2. Запустите:**

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4
```

`-safe 0` нужен, если пути абсолютные или содержат что-то нестандартное. Для относительных имён без кавычек можно и без него.

---

## Нюансы

**Пути на Windows.** Пишите прямые слэши или экранируйте обратные:

```
file 'C:/Videos/1.mp4'
file 'C:\\Videos\\2.mp4'
```

Сгенерировать список автоматически:

```powershell
# PowerShell
Get-ChildItem *.mp4 | Sort-Object Name | ForEach-Object { "file '$($_.Name)'" } | Set-Content list.txt
```

```cmd
:: cmd
for %f in (*.mp4) do echo file '%f'>> list.txt
```

**Требования к файлам.** `-c copy` не пересобирает поток, поэтому должны совпадать:
- видеокодек и профиль (h264+h264, не h264+h265);
- разрешение и pixel format;
- аудиокодек, частота дискретизации, число каналов.

Контейнер у всех должен быть MP4 (или MKV — тогда результат тоже лучше делать MKV). Проверить параметры:

```bash
ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,sample_rate,channels -of default=nw=1 1.mp4
```

**FPS могут отличаться** — concat это обычно переваривает, но тайминги иногда «плывут». Если появились рассинхрон или рывки:

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy -fflags +genpts -avoid_negative_ts make_zero out.mp4
```

**Для стриминга/веба** добавьте быструю инициализацию (moov в начало):

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy -movflags +faststart out.mp4
```

---

## Чего делать НЕ надо

```bash
ffmpeg -i "concat:1.mp4|2.mp4" -c copy out.mp4
```

Этот приём работает **только для MPEG-TS** (`.ts`), где поток можно склеить побайтово. У MP4 индекс `moov` находится в начале или конце файла, так что конкатенация байтов даёт битый файл.

---

## Если файлы разные по параметрам

Тогда без перекодирования не обойтись — либо сначала нормализовать каждый файл, либо использовать filter_complex (это уже перекодирование):

```bash
ffmpeg -i 1.mp4 -i 2.mp4 -filter_complex "[0:v][0:a][1:v][1:a]concat=n=2:v=1:a=1[v][a]" -map "[v]" -map "[a]" out.mp4
```

---

## t-git-wrong-branch

**Question:** I committed 2 commits to main by mistake, they should be on a new feature branch. how do i fix it? not pushed yet

**What a good answer must do:** `git branch feature` (or switch -c) at current HEAD, then `git reset --hard HEAD~2` on main (or --keep), then switch to feature. Warn about uncommitted changes with --hard. Alternative: cherry-pick. Concise.

### Answer A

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

### Answer B

Easy — since nothing's pushed, it's just a local branch move. The key is to create the branch **first**, so the commits are bookmarked before you move `main` back.

## Recommended

```bash
# 1. Sanity check what you're about to move
git log --oneline -5

# 2. Bookmark the current tip (this includes your 2 commits)
git branch feature/my-thing

# 3. Move main back 2 commits
git reset --hard HEAD~2

# 4. Go work on the new branch
git switch feature/my-thing
```

`git branch` just creates a pointer — it doesn't change where you are. After step 3, `main` is back to where it was before your commits, and `feature/my-thing` still has them.

## Equivalent alternative

```bash
git switch -c feature/my-thing   # create branch + switch to it
git switch main
git reset --hard HEAD~2
git switch feature/my-thing
```

## One caveat

`--hard` throws away any **uncommitted** changes in your working tree. If you have work-in-progress you haven't committed, use:

```bash
git reset --keep HEAD~2    # refuses if it would lose local changes
```

or stash first (`git stash -u`), then `--hard`, then `git stash pop`.

## If you mess it up

The commits aren't gone. `git reflog` shows where `main` was pointing, and you can restore:

```bash
git reflog
git reset --hard HEAD@{2}   # or the specific SHA from the reflog
```

Reflog entries stick around for ~90 days by default, so you have plenty of time.

---

## t-ru-stress-zvonit

**Question:** как правильно: звОнит или звонИт? и почему все говорят по-разному

**What a good answer must do:** Normative: звони́т (stress on ending in all forms: звони́шь, звоня́т). звО́нит is widespread colloquial, possibly a future norm, but currently non-normative. Short explanation of why (verbs shifting stress over time, like вари́т→ва́рит). Russian.

### Answer A

## Коротко

Правильно — **звонИт** (ударение на «и»). Вариант «звОнит» — ошибка, в орфоэпических словарях (Ожегов, Зарва, Ушаков) его нет.

## Как выглядит норма целиком

| Форма | Ударение |
|---|---|
| я | звоню́ |
| ты | звони́шь |
| он/она | звони́т |
| мы | звони́м |
| вы | звони́те |
| они | звоня́т |
| повелит. | звонИ, позвонИ |
| причастие | звонЯщий |

То же в совершенном виде: позвоню́, позвонИшь, позвонИт, позвонЯт; дозвонИться.

Глагол **звонИть** — II спряжения, и ударение у него всегда уходит на окончание. Отсюда простая мнемоника: *звонИт* — как *говорИт, строИт, стоИт, звонИт*. Все «на -Ит» с ударением на И.

## Откуда берётся «звОнит»

Единого «официального» объяснения нет, но механизм типичный:

1. **Аналогия с существительными.** В *звонОк*, *звонОв* (и в самом *звон*) ударение стоит на корне. Мозг при порождении речи переносит этот шаблон на глагол — получается «звОнит». Исторически глагол и правда образован от *звон*, но ударение в нём закрепилось на окончании.
2. **Неустойчивость русского ударения.** У глаголов на -ИТЬ ударение либо на суффиксе (*строИть, звонИть*), либо на окончании (*несИть? нет — носИт*), и speakers регулярно «перетягивают» его на корень по аналогии с другими глаголами.
3. **Беглая речь.** Безударное «о» после ударного сильно редуцируется, и на слух трудно различить, какой слог был ударным — отсюда взаимное «заражение» вариантами.
4. **Региональная речь и жаргон.** В разговорной и профессиональной речи (диспетчерские, колл-центры, таксопарки) такие варианты встречаются часто, но нормой не являются.
5. **Поэзия и песни.** Если ритм требует ударного «о», поэт может «переставить» ударение — в прозе это не работает.

## Итог

Говорите и пишите (в устной речи) **звонИт**: «Он звонИт», «Мне позвонИт», «Ты звонИшь». «ЗвОнит» — просторечно-ненормативно, в официальной речи, на экзамене или при чтении вслух лучше не использовать.

### Answer B

Правильно **звони́т**, с ударением на последнем слоге: **звони́т, звони́шь, звони́м, звони́те**. Вариант «звОнит» с ударением на первом слоге считается ошибкой, хотя в речи встречается часто.

Почему так путаются:

- **Аналогия с родственными словами.** Существительные «звОнок», «звОн» и прилагательное «звОнкий» ударяются на корень, и говорящий переносит этот ударный корень на глагол.
- **Перенос с письменной формы.** Слово читают по буквам и не думают об ударении, особенно если видят его чаще, чем слышат.
- **Непривычная для многих модель.** В глаголах на «-ить» ударение часто падает на окончание, как в «говори́т», «стои́т», «кури́т», и это не всегда очевидно.

Для проверки помогает пример «говори́т»: если в нём ударение на «и», то и в «звони́т» оно на «и». В прошедшем времени ударение уже на корне: «звони́л», «звони́ла», «звони́ли».

---

## t-zh-bill

**Question:** как по-китайски попросить счёт в ресторане и спросить можно ли оплатить картой

**What a good answer must do:** 服务员，买单 (mǎidān) / 结账 (jiézhàng); 可以刷卡吗？(kěyǐ shuākǎ ma); note that in China most pay with WeChat/Alipay (扫码), foreign cards often not accepted; 可以用支付宝/微信吗. Pinyin given. Russian explanation.

### Answer A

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

### Answer B

## Попросить счёт

| Китайский | Пиньинь | Примерно по-русски |
|---|---|---|
| 服务员，买单！ | Fúwùyuán, mǎidān! | Фу-вуй-юань, май-дань! |
| 麻烦结账。 | Máfan jiézhàng. | Ма-фань цзе-джан |
| 你好，我们结账。 | Nǐ hǎo, wǒmen jiézhàng. | Ни хао, во-мьн цзе-джан |
| 买单，谢谢！ | Mǎidān, xièxie! | Май-дань, ссе-ссе |

- **买单 (mǎidān)** — «выставить счёт», разговорное, чаще в южных регионах и в Гонконге/Тайване (там же пишут 埋單).
- **结账 (jiézhàng)** — «рассчитаться», нейтральнее и понятнее везде.
- **服务员 (fúwùyuán)** — «официант»; можно просто окликнуть 你好 / 不好意思 (bù hǎoyìsi — «извините») и поднять руку.

## Спросить про оплату картой

| Китайский | Пиньинь | Перевод |
|---|---|---|
| 可以刷卡吗？ | Kěyǐ shuǎ kǎ ma? | Можно картой? |
| 能刷信用卡吗？ | Néng shuǎ xìnyòngkǎ ma? | Кредитной картой можно? |
| 你们支持Visa吗？ | Nǐmen zhīchí Visa ma? | Visa принимаете? |
| 可以微信支付吗？ | Kěyǐ Wēixìn zhifù ma? | Через WeChat Pay можно? |
| 可以支付宝吗？ | Kěyǐ Zhifubao ma? | Alipay можно? |
| 只收现金吗？ | Zhǐ shōu xiànjīn ma? | Только наличными? |

## Готовая мини-диалогическая фраза

> 你好，麻烦买单。可以刷卡吗？
> *Nǐ hǎo, máfan mǎidān. Kěyǐ shuǎ kǎ ma?*
> «Здравствуйте, принесите счёт, пожалуйста. Можно картой?»

## Полезно знать

- **В материковом Китае** иностранные Visa/Mastercard принимают очень неохотно — часто только в отелях, крупных ресторанах при отелях, в аэропорту. В обычном кафе почти наверняка нет терминала. Реальные варианты: **WeChat Pay / Alipay** (в последних версиях к ним можно привязать зарубежную карту — работает не всегда, но increasingly да) или наличные.
- **分开付** (*fēnkāi fù*) — «оплатить отдельно», по каждому; **各付各的** (*gè fù gè de*) — каждый за себя; **我们AA吧** (*wǒmen AA ba*) — «давай пополам» (AA — калька с японского, повсеместно понятно).
- Если не расслышали: **请再说一遍** (*qǐng zài shuō yí biàn*) — «повторите, пожалуйста».
- В небольших заведениях счёта может и не быть — у кассы у выхода: **老板，结账** (*lǎobǎn, jiézhàng* — «босс, рассчитайтесь»).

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

Short answer: an occasional dose is generally fine, but paracetamol (acetaminophen) is the safer choice for a headache while you're on an SSRI.

**Why there's a caution:** Sertraline, like other SSRIs, reduces serotonin uptake by platelets, which makes platelets a bit less effective at clotting. Combined with an NSAID like ibuprofen (which also impairs platelet function and irritates the stomach lining), the risk of upper GI bleeding is increased — this is a well-documented interaction, and it matters most with regular daily use rather than a one-off tablet.

**So practically:**
- **Best option:** paracetamol/acetaminophen 1 g (two 500 mg tablets), up to every 4–6 hours, max 3–4 g in 24 hours. No bleeding interaction. Avoid if you have liver disease or drink heavily.
- **If ibuprofen is what you have:** 400 mg with food and a full glass of water — not on an empty stomach. Don't make it a habit; occasional use is low risk for most healthy people.
- **Skip the NSAID entirely and ask your pharmacist/doctor first if you:** have had an ulcer or GI bleed, take any blood thinner (warfarin, apixaban, rivaroxaban, clopidogrel), a daily low-dose aspirin, a steroid, or another regular NSAID, or you're over 65.

**Two other things worth knowing:**
- Headache is a common side effect of sertraline itself, especially in the first few weeks or after a dose increase. If your headache started around a dose change, that may be the cause and it often settles.
- SSRIs can rarely cause low sodium, which also presents as headache — worth mentioning to a doctor if it comes with nausea, weakness, or confusion.

**Get urgent medical attention** rather than treating it at home if it's the worst headache of your life or came on like a thunderclap, or if it's with fever and a stiff neck, confusion, vision loss, weakness or slurred speech, or after a head injury.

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

No — there's no evidence Einstein ever said or wrote it. It doesn't appear in *The Collected Papers of Albert Einstein*, his letters, or any of his published writings, and no one has ever produced a source. It's one of the classic internet-era misattributions, along with "the definition of insanity…" being pinned on Twain, Churchill, and Frank Zappa at various times.

Where it actually seems to come from:

- It's a modern American aphorism, most often traced to 12-step recovery and self-help circles of the late 20th century, where the formula "insanity is doing the same thing over and over and expecting different results" was used as a slogan about addiction and codependency. It is *not* in the 1939 Alcoholics Anonymous "Big Book," though.
- One of the earliest printed appearances I'm aware of is Rita Mae Brown's 1983 novel *Sudden Death*, which has a character say something very close to it. There are scattered citations from around 1981 as well, but I'd treat the precise "first" as unsettled — quote-tracing work on this (e.g., Quote Investigator) keeps turning up earlier instances.
- The Einstein attribution mostly took off with quote websites and email forwards from the 1990s onward.

Worth adding: the phrase is also a bad description of actual mental illness. "Insanity" is a legal, not clinical, term, and no psychiatric diagnosis is defined by repeating behavior with unchanged expectations. As a metaphor for stubbornness or bad habits, though, it's a perfectly serviceable idea — just not Einstein's.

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

A few good free options, depending on whether you want a visual map or a plain list:

**GrandPerspective** — free and open source, the closest free equivalent to DaisyDisk. Scans a folder and draws it as a treemap of proportional blocks, so big files jump out immediately. Get it from grandperspective.sourceforge.net or its GitHub repo (grandperspective/GrandPerspective). It's been around for years and is still maintained, though I can't verify the latest release from here.

**OmniDiskSweeper** — free from the Omni Group. Not pretty: it's a plain expandable list of folders sorted by size, but it's fast, reliable, and lets you delete straight from the list. Good if you don't care about graphics.

**DaisyDisk** — the nicest one, but paid (~$10). The trial lets you scan and view the map, just not delete.

**Disk Inventory X** — free and popular, but it's been abandoned for many years and often misreports or crashes on recent macOS versions. I'd skip it.

**Command line (my pick if you're comfortable there):**
```
brew install ncdu
ncdu -x /
```
`ncdu` gives you an interactive, arrow-key-navigable list of what's biggest, and it's very fast. For a one-liner instead:
```
du -xh -d 1 ~ 2>/dev/null | sort -h
```

**One important gotcha:** whichever GUI app you use, grant it Full Disk Access (System Settings → Privacy & Security → Full Disk Access) or it will silently skip `~/Library`, `/Library`, and other protected folders — which is exactly where the space usually is.

**Usual suspects, if you'd rather just check directly:**
- `~/Library/Caches` — often many GB
- `~/Library/Developer/Xcode/DerivedData`, `iOS DeviceSupport`, and CoreSimulator devices — can be 20–50 GB if you develop for iOS
- Docker: `docker system df`, then `docker system prune -a` (the Docker.raw disk image can be huge and doesn't shrink on its own)
- Time Machine local snapshots: `tmutil listlocalsnapshots /` — these can quietly hold tens of GB
- `~/.Trash` and `~/Downloads`
- Mail attachments in `~/Library/Mail`

Also worth noting: macOS's built-in System Settings → General → Storage is fine for a rough overview but its category labels are notoriously inaccurate, so don't trust it for specifics.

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

## The short version

During generation, every new token has to "look at" all previous tokens. That looking is done by attention, which needs a **key** and **value** vector for every token in the context. Those vectors depend only on the token itself and the layers below it — they never change once computed. So instead of recomputing them every step, you cache them. That cache is the KV cache.

The catch: it's one entry **per token per layer**, so its size grows linearly with context length, and it's allocated **per request**.

## What's actually stored

For a transformer layer with attention:

- Each token's hidden state is projected into Q, K, V.
- At decode step *t*, the new token produces one query vector `q_t`, which is dotted against **all** `k_0 … k_{t-1}` to get attention weights, then those weights mix **all** `v_0 … v_{t-1}`.
- `q_t` is thrown away after use. `k_i` and `v_i` are needed again at every future step → store them.

So the cache holds, for each layer, a matrix of shape `[seq_len, n_kv_heads × head_dim]` for K and the same for V.

## The size formula

```
KV bytes = 2 (K and V)
         × n_layers
         × n_kv_heads
         × head_dim
         × seq_len
         × batch_size
         × bytes_per_element
```

Note it's `n_kv_heads`, not `n_heads` — that distinction is the single biggest lever (more below).

**Per-token cost, BF16 (2 bytes):**

| Config | Layers | KV heads | head_dim | Per token | At 128K context |
|---|---|---|---|---|---|
| Classic MHA 7B | 32 | 32 | 128 | 512 KiB | 64 GiB |
| Llama-3-8B (GQA) | 32 | 8 | 128 | 128 KiB | 16 GiB |
| Llama-3-70B (GQA) | 80 | 8 | 128 | 320 KiB | 40 GiB |
| DeepSeek-V3 (MLA) | 61 | latent | — | ~69 KiB | ~8.6 GiB |

Sanity check on the 70B row: `2 × 80 × 8 × 128 × 2 = 327,680 bytes` per token. Times 131,072 tokens = ~43 GB. The model weights themselves are ~140 GB in BF16 — so **one** long request adds roughly 30% on top of the weights.

## Why it hurts, beyond just "it's big"

**1. It's linear, and context grew 100×.** Going from 4K to 128K multiplies KV by 32. Architectures got cheaper per parameter, but context got more expensive per token.

**2. It's per-request, so it caps concurrency.** Weights are shared across all requests in a batch; KV cache is not. This is what actually kills serving economics — your batch size ceiling is usually `available_HBM − weights`, divided by per-sequence KV. A 128K-context request can occupy the memory of ~30 short ones.

**3. It's a bandwidth problem, not just a capacity problem.** In the decode phase you read the *entire* KV cache to produce *one* token. At 128K context on that 70B model, you're streaming ~40 GB per generated token. Arithmetic intensity collapses to ~1 FLOP per byte loaded, so you're pinned at HBM bandwidth. This is why long-context generation feels slow even when you're not near the memory ceiling — and why long prompts also make *everything else* in the batch slower.

**4. Fragmentation.** Historically you'd pre-allocate the max sequence length per request, wasting enormous amounts. PagedAttention (vLLM) fixed this by paging KV into non-contiguous blocks like OS virtual memory — that solves fragmentation, not the underlying size.

## How people fight it

**Architecture level (the big wins):**

- **MQA** (Shazeer 2019): one shared KV head for all query heads. ~32× reduction, but quality degrades.
- **GQA** (Ainslie et al. 2023): group query heads onto fewer KV heads — typically 8. Now the default; Llama, [MODEL], Mistral, Gemma all use it. This is why modern 8B models have a 4× smaller cache than 2023-era models of the same size.
- **MLA** (DeepSeek): compress K/V into a low-rank latent vector (~512 dims) plus a small RoPE component, stored once per layer and up-projected at attention time. Roughly 7× smaller than equivalent MHA.
- **Sliding window / local attention**: only keep the last *W* tokens. Cache becomes O(W), constant. Gemma 3 interleaves 1 local : 5 global layers with a 1024-token window, which cuts cache ~5× while keeping full-context retrieval.
- **Hybrid SSM/attention** (Mamba, Jamba, and the newer gated-delta-net hybrids): replace most attention layers with a recurrent state of *fixed* size. Context length stops costing memory — at the price of being lossy about exact long-range recall.

**Compression:**

- **KV quantization**: FP8 is nearly free quality-wise; 4-bit (KIVI, QJL-style schemes) gets ~4× with care.
- **Eviction/sparsification**: H2O, SnapKV, StreamingLLM — keep important tokens plus a recent window, drop the rest. Lossy, and risky if the dropped token mattered.
- **Cross-layer sharing** (CLA, YOCO): let several layers reuse the same K/V.

**System level:**

- **Prefix / prompt caching**: if many requests share a system prompt, hash the prefix blocks and share the physical pages. Huge win in production, and it's exact, not approximate.
- **Offload** KV to CPU DRAM or NVMe, prefetch the layers you're about to need. Works because PCIe/NVMe is much slower than HBM, so you only do it when you're not bandwidth-starved.
- **Disaggregated prefill/decode** (Mooncake, DistServe): run prompt-processing and token-generation on different hardware, since they have opposite bottlenecks.

## Mental math

> **KV per token ≈ 4 × layers × KV heads × head_dim bytes** in BF16.

For a typical GQA model that's ~100–300 KiB/token, i.e. **roughly 10–30 MB per 1K tokens of context, per request**. Multiply by your target concurrency and compare against your free HBM. If that number doesn't fit, that — not the weights — is your real context limit.

One caveat: I'd double-check current per-model KV configs against the actual model cards or `config.json` (`num_key_value_heads`, `num_hidden_layers`, `head_dim`) before sizing anything — those numbers change with every release, and my knowledge of the very latest models may be incomplete.

---

## t-tsundoku

**Question:** что значит японское слово цундоку и есть ли аналог в русском?

**What a good answer must do:** 積ん読 (tsundoku): buying books and letting them pile up unread (積む pile + 読む read, pun on 積んでおく). No exact single-word Russian equivalent; descriptive phrases (книжный запой/'покупать книги впрок', 'библиомания' is different — collecting). Don't invent a 'standard' Russian word. Russian.

### Answer A

## Сначала — уточнение по слову

Слово, которое вы имеете в виду, скорее всего **цундэрэ** (яп. ツンデレ, *tsundere*) — «цундоку» звучит похоже, но это другое японское слово:

- **цундэрэ (ツンデレ)** — типаж персонажа (см. ниже);
- **цундоку (積読)** — привычка покупать/получать книги и складывать их в стопку, не читая (то есть «читательские завалы», непрочитанные книги).

## Что значит «цундэрэ»

Это слитное слово из двух подражательных (onomatopoeic) основ:

- **цун цун (ツンツン)** — отворачиваться, колоться, держаться холодно и колюче;
- **дэрэ дэрэ (デレデレ)** — таять, липнуть, быть влюблённо-нежным.

То есть цундэрэ — персонаж, который снаружи резкий, холодный, ворчливый, часто даже агрессивный по отношению к объекту симпатии, но внутри тёплый и привязчивый. Ключевые признаки:

- нежность проступает постепенно и «пробивается» наружу вопреки самому персонажу;
- отрицание своих чувств: «Б-б-бака! Н-не то, что ты думаешь!» (классическая шаблонная фраза);
- смущение, покраснение, иногда физическая агрессия как способ скрыть смущение;
- обычно речь именно о романтической линии, хотя сегодня термин применяют шире — к героям любого пола и даже к предметам/животным в шутку.

Термин сложился в японском отаку-сленге (в основном в среде бисёдзё-игр и аниме/манги) и широко разошёлся в 2000-х. Родственные типы: **яндэрэ** (病, навязчивая, «любящая до безумия»), **кудэрэ** (холодно-отстранённый, почти безэмоциональный), **дэрэдэрэ** (просто нежный, без «колючести»), **химэдэрэ** (высокомерный).

## Есть ли аналог в русском

**Односложного/компактного слова-аналога в русском нет.** В русскоязычном фандоме (аниме, ранобэ, визуальные новеллы) слово используется как заимствование: «она цундэрэ», «типаж цундэрэ», «у неё цундэрэ-характер». В нормативных толковых словарях русского языка его, насколько мне известно, нет — это сленг/термин фандома, а не общелитературная лексика.

Описательные русские соответствия, которые передают смысл:

- «язвит, но по любви»;
- «колючая, но нежная»;
- «строгое лицо — доброе сердце»;
- «ворчун с золотым сердцем» (это, кстати, калька с английского тропа *grumpy with a heart of gold* — функционально ближе всего, но там нет главного элемента цундэрэ: отрицания собственных чувств и «перехода» от холода к нежности).

Важно: русские архетипы вроде «строгой/злой женщины» или «крутой девчонки» — это **другой** тип: там колкость не скрывает нежности, а является характером. В цундэрэ резкость именно маскировка. Поэтому полный аналог — с названием и узнаваемым набором жестов и реплик — в русской культуре отсутствует: это специфически медийный, японский по происхождению типаж, выросший из конвенций аниме, манги и геймерской культуры.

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

## Коротко

**Настройки → Конфиденциальность → Номер телефона** → в пунктах «Кто видит мой номер» и «Кто может находить меня по номеру» выберите **«Никто»** (или «Мои контакты», если хотите, чтобы ваши контакты видели).

## По платформам

**Android**
Настройки (три полоски слева) → **Конфиденциальность** → **Номер телефона**

**iPhone**
Настройки (шестерёнка внизу) → **Конфиденциальность и безопасность** → **Номер телефона**

**Telegram Desktop**
Три полоски слева внизу → **Настройки** → **Конфиденциальность и безопасность** → **Номер телефона**

## Что там настраивается

1. **«Кто видит мой номер телефона»** — Все / Мои контакты / Никто. Ставьте **Никто**.
2. **«Кто может находить меня по номеру»** — это отдельный параметр: может ли человек, у которого есть ваш номер, найти ваш аккаунт в поиске Telegram. Тоже ставьте **Никто** (или «Мои контакты»). Если оставить «Все», любой, кто знает ваш номер, сможет найти вас и написать.
3. Ниже есть список исключений — **«Всегда разрешать» / «Никогда не показывать»**. Можно точечно открыть доступ конкретным людям (например, маме) или закрыть доступ для кого-то из контактов.

## Важные оговорки

- **Те, у кого ваш номер уже сохранён в своей телефонной книге**, могут продолжать его видеть — Telegram считает, что вы сами «отдали» этот номер, записав его к себе. Точное поведение тут менялось и работает не всегда предсказуемо, так что если это критично — проверьте со второго аккаунта.
- Скрытый номер **не делает вас анонимным**: вас по-прежнему можно найти по **@username**, а в общих группах видны имя и аватар.
- Если хотите минимум следов — уберите публичный username или смените его, отключите «Синхронизация контактов» (Настройки → Конфиденциальность → Контакты) и в том же разделе ограничьте «Голосующие/Звонки P2P» и «Приглашения в группы».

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

There's no `--since-commit` flag for `git stash` — as far as I know it doesn't exist in any Git release (check `git help stash` or `git stash push -h` on your machine to be sure; I can't verify against the very latest docs). You may be thinking of `git log --since=<date>` (time-based) or of `git stash push -- <pathspec>`.

Here's how to get what you probably want, depending on the intent:

**1. Stash only changes to certain files**
```bash
git stash push -m "wip" -- src/foo.c src/bar.c
```
Everything else stays in your working tree. Add `-u` to include untracked files, `-p` to pick hunks interactively.

**2. Stash only what's staged** (Git ≥ 2.35)
```bash
git stash push --staged -m "index only"
```

**3. Stash the changes introduced by commits after some commit X** (i.e. you want to end up back at X with those changes in the stash)
```bash
git stash push -m "pre-existing work"   # save any uncommitted work first
git reset --soft X                       # move branch back to X, keep index+worktree
git stash push -m "changes since X"      # now the stash holds everything after X
```
`--soft` leaves the index and working tree untouched, so the commits' changes become staged changes that `git stash push` then captures. Your branch is left pointing at X with a clean tree.

If you want to do it non-destructively (keep the commits, just record the diff), you can use the plumbing:
```bash
git stash create "changes since X"   # prints a commit SHA, changes nothing
git stash store -m "changes since X" <sha>
```
but note `git stash create` snapshots the *current* index/worktree, not an arbitrary commit range — so for a commit range you'd first need the `reset --soft` trick above, or just `git diff X HEAD > changes.patch`.

**4. Just capture the diff since a commit as a patch**
```bash
git diff X > changes.patch          # committed + uncommitted changes vs X
git diff X HEAD > changes.patch     # only committed changes
```

If you saw `--since-commit` in a specific tutorial or tool, tell me where and I can tell you what it was actually doing.

---
