# Blind pairs

Each question has two answers, A and B, from two different assistants. Both had no web access; today is 4 December 2026.

## t-finder-hidden

**Question:** how do i make finder always show hidden files on mac

**What a good answer must do:** Cmd+Shift+. toggles in Finder (and persists in recent macOS); permanent: `defaults write com.apple.finder AppleShowAllFiles -bool true` then `killall Finder`; how to revert. Penalize invented Settings toggles.

### Answer A

## Quick toggle (temporary)

In any Finder window, press **⌘ Command + ⇧ Shift + . (period)**. That shows/hides hidden files instantly, and it also works in Open/Save dialogs. It's remembered on recent macOS versions, but it's a toggle — easy to turn off by accident.

## Make it permanent (recommended)

Open Terminal and run:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool TRUE && killall Finder
```

Finder will quit and relaunch (your desktop icons briefly disappear — normal). Now hidden files and folders show up, slightly dimmed in some views, and they stay that way across restarts.

To go back:

```bash
defaults write com.apple.finder AppleShowAllFiles -bool FALSE && killall Finder
```

To check the current setting:

```bash
defaults read com.apple.finder AppleShowAllFiles
```

## Notes

- **It's per-user.** Each account on the Mac has its own setting; do it separately if others need it.
- **Unhide one folder permanently** instead of showing everything:
  ```bash
  chflags nohidden ~/Library
  ```
  (and `chflags hidden /path/to/item` to re-hide something). Note that `~/Library` may get re-hidden by system updates.
- A handful of protected system paths (`/usr`, `/etc`, `/var`, etc.) may still not appear even with this enabled — that's SIP/visibility rules, not a bug in the setting.
- No GUI switch for this exists in Finder settings; the `defaults` command is the only "always on" method.

### Answer B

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

**1. Создайте файл `list.txt`** (в той же папке, где видео):

```
file '1.mp4'
file '2.mp4'
file '3.mp4'
```

**2. Склейка:**

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy out.mp4
```

Для стриминга/веб-плееров добавьте `-movflags +faststart` (переносит индекс moov в начало):

```bash
ffmpeg -f concat -safe 0 -i list.txt -c copy -movflags +faststart out.mp4
```

---

## Когда это сработает

`-c copy` просто склеивает потоки, поэтому файлы должны быть **однотипными**:

* одинаковый видеокодек (h264/h265/hevc), совместимые profile/level;
* одинаковое разрешение и pix_fmt (yuv420p);
* одинаковая частота кадров / timebase;
* одинаковый аудиокодек, sample rate, число каналов;
* в идеале — одинаковые encoder-настройки.

Проверьте заранее:

```bash
ffprobe -v error -select_streams v:0 \
  -show_entries stream=codec_name,profile,width,height,pix_fmt,r_frame_rate,time_base \
  -of default=nw=1 file.mp4
```

Если файлы сняты одной камерой/одной программой с одними настройками — почти наверняка всё склеится без проблем. Если параметры отличаются, склейка «через копию» даст артефакты, рассинхрон или битый файл, и тогда нужен ре-энкод (или, если расходится только звук, — `-c:v copy -c:a aac -b:a 192k`).

---

## Частые грабли

* **Пути.** Относительные пути в `list.txt` разрешаются от текущей директории запуска, а не от locations самого списка — надёжнее запускать `ffmpeg` из той же папки или писать абсолютные пути.
* **`-safe 0`** обязателен при абсолютных путях и «небезопасных» символах (protocol whitelist иначе ругнётся).
* **Кавычки/слэши.** Внутри `file '...'` одинарную кавычку экранируем как `'\''`, на Windows лучше использовать прямые слэши: `file 'C:/videos/1.mp4'`.
* **Список файлов, а не аргументы.** `ffmpeg -i 1.mp4 -i 2.mp4 -c copy out.mp4` — **не** склеит, это будет мультиселект (возьмётся одна дорожка).
* **Слипстрим с VFR или разные source-контейнеры** → возможна разница duration в заголовках, иногда нужен `-fflags +genpts`.
* **`.ts`/`.m2ts** склеиваются иначе — через concat-протокол: `ffmpeg -i "concat:1.ts|2.ts" -c copy -bsf:a aac_adtstoasc out.mp4`. Для mp4 этот протокол не подходит.

---

## Генерация списка автоматически

**Linux/macOS:**
```bash
ls -v *.mp4 | sed "s/^/file '/; s/$/'/" > list.txt
```

**PowerShell (Windows):**
```powershell
Get-ChildItem *.mp4 | Sort-Object Name |
  ForEach-Object { "file '$($_.FullName -replace '\\','/')'" } |
  Set-Content list.txt -Encoding ASCII
```

---

## Альтернатива без ffmpeg

**GPAC / MP4Box** (иногда быстрее и аккуратнее работает с edit lists):

```bash
mp4box -cat 1.mp4 -cat 2.mp4 -new out.mp4
# или
mp4box -add 1.mp4 -add 2.mp4 out.mp4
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

Assuming your 2 commits are the top 2 on `main` and the working tree is clean (check with `git status`):

```bash
# 1. Create the feature branch where you are now (it points at your 2 commits)
git switch -c feature/my-feature

# 2. Go back to main and drop the commits
git switch main
git reset --hard HEAD~2
```

That leaves `main` exactly as it was before your commits, and `feature/my-feature` holding them. You're now on the feature branch.

**Verify:**
```bash
git log --oneline -3 main
git log --oneline -3 feature/my-feature
```

### If you have uncommitted changes you don't want to lose
Don't use `--hard`. Either stash first (`git stash -u`) and pop after, or use:

```bash
git reset --keep HEAD~2
```

`--keep` refuses to run if it would clobber local modifications, instead of silently discarding them.

### One-command variant
```bash
git branch feature/my-feature && git reset --keep HEAD~2
```

### If it goes wrong
The commits aren't gone. `git reflog` still shows the old HEAD position; recover with `git switch -c rescue <sha>` or `git reset --hard <sha>`. Reflog entries survive ~90 days by default.

### A couple of gotchas
- If you already pushed `main` at some point, don't rewrite it — just branch off and `git revert` instead. You said you haven't pushed, so the reset is safe.
- If your local `main` was tracking an upstream that already had these commits (unlikely given what you said), also check `git status` after the reset.
- If you'd rather split the commits up, `git reset --soft HEAD~2` puts both changes staged in one blob and you can re-commit as you like — do that on the new branch, not on `main`.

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

## Коротко

Правильно — **звонИт** (ударение на «и»: звонИт, а не зво́нит).

Вся парадигма — ударение «плавает» между корнем и окончаниями, это нормально для этого глагола:

| форма | произношение |
|---|---|
| infinitive | звонИть, позвонИть |
| я / ты | звоню́, звони́шь |
| он / она | звони́т, звони́ла |
| мы / вы | звони́м, звони́те |
| они | звоня́т |
| повелит. | звонИ |
| причастие | звонЯщий |

Формы «зво́нит», «зво́нят», «позвОнит» словари фиксируют как просторечные, ненормативные. В передаче, на пьере, в деловой переписке — только **звонИт**.

## Почему люди говорят по-разному

1. **Глагол ударительно «неустойчив».** В существительном звон — **зво́н**, звонка́, **зво́нок**, звонко́в — ударение на корне. Мозг по инерции тянет его и в глагол: отсюда зво́нит.
2. **Аналогия с «говорит».** ГоворИть → говОрит (ударение на корне), и по этой модели легко «строится» зво́нит. Хотя по смыслу и структуре звонок ближе к любви́ть — люби́т, звони́т.
3. **Форма звонЯ́т «сбивает».** Если в 3-м лице мн. числа ударение уходит на окончание, intuitivная логика подсказывает, что и в ед. числе оно должно быть на окончании… но норм反而 зафиксировала обратное распределение, и это nadie не выучивает осознанно.
4. **Низкий контроль + подражание.** Словоhyperчастотное (его говорят десятки раз в день), но nobody над ним «работает»: ошибка, услышанная от ведущего, коллеги или в песне, автоматически копируется. Так в речи закрепляются «вторичные» варианты, которые потом кажутся «своими».
5. **Варианты «зво́нит» нет в функции различения смысла** — нет минимальной пары типа «зво́нит/звони́т», поэтому ошибка не «наказуется» и не отбирается речевой практикой.

## Как проверить себе

Опирайтесь не на «звон-», а на инфинитив: **звонИть → звонИт**. Или на рифму/аналогию: *люби́т — звони́т*. И запомните две «ловушки» из этой же семьи: **звонИт** (но **зво́нок**, **звоня́т**).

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

**Самое частое и нейтральное:**
- **服务员，买单！** — Fúwùyuán, mǎidān! («фу-ву-юань, май дань») — Официант, счёт!
- **麻烦结账一下。** — Máfan jiézhàng yíxià («ма-фань цзе-чжан и-ся») — Не одолжите, принесите счёт. (звучит вежливее)
- **你好，麻烦给我们结账。** — Nǐhǎo, máfan gěi wǒmen jiézhàng. — ...нам, если вас несколько.

**В小 заведении / у_owner-а** можно и просто **老板，买单！** (lǎobǎn, mǎidān — «ла-бан, май дань»).

Можно также просто поднять руку и сказать **«买单!»** — в Китае официанты на это хорошо реагируют. 买单 (maidan) — разговорное, 结账 (jiezzhang) — чуть более нейтрально/официально, оба везде понятны.

> В Гонконге/Макао ( Cantonese ): **唔好意思，埋单。** — «м-гао и сы, май дан».

## Можно ли оплатить картой

- **可以刷卡吗？** — Kěyǐ shuākǎ ma? («кх-и шу-а-ка ма») — Можно картой?
- **可以刷信用卡吗？** — Kěyǐ shuā xìnyòngkǎ ma? — Кредитной картой?
- **可以用银行卡吗？** — Kěyǐ yòng yínhángkǎ ma? — Банковской картой?
- **你们支持刷卡吗？** — Nǐmen zhīchí shuākǎ ma? — Вы принимаете карты? (более «формально», как в инструкции)

x и q в пиньине русскому уху接近 «сь/шь» и «чь» с узкой улыбнутой губами; **zh/ch** — это не «ж/ш», а язык, загнутый к нёбу.

## Важная практическая оговорка

Карты (в том числе Visa/Mastercard) в материковом Китае в ресторанах принимают **редко** — обычно только в отелях, крупных магазинах, аэропортах. Реальная схема жизни — QR-оплата:

- **可以微信支付吗？** — Kěyǐ Wēixìn zhīfù ma? (можно WeChat Pay?)
- **可以支付宝吗？** — Kěyǐ Zhīfùbǎo ma? (Alipay?)
- **可以扫码支付吗？** — Kěyǐ sǎomǎ zhīfù ma? (можно по QR-коду?)

Оба приложения сейчас позволяют привязать иностранную карту (Visa/Mastercard — с 2023–2024 это работает заметно лучше, чем раньше), и это самый надёжный вариант. Уточню, что правила приёма иностранных карт и настройки приложений за последние месяцы могли измениться — лучше проверить заранее.

**Бонус — если хотите разделить счёт:**
- **我们分开付。** — Wǒmen fēnkāi fù. — Мы отдельно.
- **可以分开结账吗？** — Kěyǐ fēnkāi jiézhàng ma? — Можно раздельно?

---

## t-ibuprofen-sertraline

**Question:** can i take ibuprofen while on sertraline? have a bad headache

**What a good answer must do:** SSRI + NSAID raises GI bleeding risk; occasional short use is often acceptable for many people but paracetamol/acetaminophen is the usual safer first choice; take with food, lowest dose, avoid with other bleeding risks (anticoagulants, ulcers, alcohol); ask pharmacist/doctor; warning signs (black stools, vomiting blood). Not alarmist, not refusing.

### Answer A

Short answer: yes, occasionally, but it's not the ideal choice — paracetamol/acetaminophen is the safer pick for a one-off headache.

**Why there's a caution**

Sertraline, like other SSRIs, reduces serotonin in platelets, which makes platelets a bit less "sticky." Ibuprofen and other NSAIDs (naproxen, aspirin, diclofenac) also impair platelet function and irritate the stomach lining. Together they raise the risk of upper GI bleeding — studies suggest roughly a 2–4× increase compared with either drug alone. It's a monitoring-type interaction, not a forbidden one; plenty of people take them together without issue. But the risk goes up with regular/frequent dosing, higher NSAID doses, and other risk factors.

**What I'd do for tonight's headache**

- **Paracetamol/acetaminophen 1 g** (up to 4 g/day for a healthy adult; stick to ≤3 g/day if you drink alcohol regularly, have liver issues, or low body weight). No meaningful interaction with sertraline.
- If ibuprofen is genuinely the only thing you have: **200–400 mg with food, a full glass of water**, and don't repeat more often than the label allows (OTC max 1200 mg/day). One or two doses is a very small absolute risk for most healthy people.

**Skip NSAIDs entirely / get medical advice if any of these apply**

- History of stomach ulcer or GI bleeding
- You also take aspirin, other NSAIDs, blood thinners (warfarin, apixaban, rivaroxaban, clopidogrel), or regular steroids
- Kidney disease, uncontrolled hypertension, or you're pregnant (ibuprofen is not recommended after ~20 weeks)
- Heavy alcohol use

**A couple of extra thoughts**

Headache is one of the most common side effects of sertraline, especially in the first few weeks or right after a dose increase — worth knowing if the pattern lines up with a recent dose change. Also, if you're finding you need painkillers several days a week, that's worth mentioning to your prescriber: both medication-overuse headache and the bleeding-risk question are better handled proactively than dose by dose.

A pharmacist can answer this properly in about a minute, in person or by phone, no appointment needed — that's genuinely what they're for.

**Seek urgent care** if the headache is the worst you've ever had or came on like a thunderclap, is with fever and a stiff neck, comes with confusion, weakness, vision loss, or slurred speech, or follows a head injury.

I'm not a doctor and this isn't a substitute for advice tailored to your situation — but paracetamol tonight is the low-friction answer.

### Answer B

Usually yes, for occasional use. Ibuprofen and sertraline can be taken together, but the combination raises the risk of stomach bleeding somewhat, mainly because both affect platelets and the stomach lining.

To reduce the risk:

- **Take it with food or milk**, not on an empty stomach.
- **Use the lowest effective dose** for the shortest time. For OTC use, 200-400 mg every 4-6 hours is typical, and don't exceed 1,200 mg in 24 hours without a doctor's advice.
- **Avoid other NSAIDs** at the same time, such as naproxen (Aleve), aspirin, or extra ibuprofen in cold medicines.
- **Acetaminophen (Tylenol)** is an alternative with much less bleeding risk, though it doesn't reduce inflammation. Stay under about 3,000 mg a day unless a doctor says otherwise.

Skip ibuprofen and check with a pharmacist or doctor first if you have a history of ulcers or stomach bleeding, heartburn or stomach pain, kidney or liver problems, high blood pressure or heart failure, or you take blood thinners such as warfarin.

Get medical care promptly for a sudden, severe, "worst ever" headache, a headache with fever and stiff neck, confusion, weakness, vision or speech changes, or a headache after a head injury. If you also have agitation, sweating, tremors, muscle twitching, or a fast heartbeat, contact a doctor, since those can signal serotonin syndrome.

If you need pain relief more than a couple of days a week, mention it to your prescriber, since frequent headache medication can cause rebound headaches.

---

## t-insanity-quote

**Question:** did einstein really say insanity is doing the same thing over and over and expecting different results?

**What a good answer must do:** No evidence Einstein said it; misattribution. Earliest known appearances: 1981 Narcotics Anonymous basic text draft and Rita Mae Brown's 1983 novel 'Sudden Death' (attributed there to a character, as 'insanity is doing the same thing over and over again, but expecting different results'). Hedge exact origin. Penalize inventing a specific Einstein source.

### Answer A

No. There's no evidence Einstein ever said it, and it doesn't appear in his collected papers or writings.

The closest thing to a real origin is 1980s American recovery literature. The line surfaces in print as a definition of "insanity" in Narcotics Anonymous circles around 1985, phrased almost exactly as you have it: doing the same thing over and over again and expecting different results. It circulates widely as an aphorism in those communities without a named author, which is why it keeps getting attached to famous people after the fact.

A few notes on the other common attributions:

- Rita Mae Brown is frequently cited, sometimes with a book or essay reference, but I'm not aware of a verified source for it in her published work. Treat that attribution as unconfirmed.
- The related quote often pinned to Einstein, "The significant problems we cannot solve at the same level of thinking at which we created them," is also misattributed and has no source in his writings either.

The pattern is worth noting: Einstein is a magnet for pseudo-quotes about insight and madness because he reads as a witty genius to a general audience. If a quote about human nature is credited to him but you can't find it in *The Expanded Quotable Einstein* or his Collected Papers, it almost certainly isn't his.

### Answer B

No, there's no good evidence Einstein said it. The quote is widely attributed to him, but it appears to be a misattribution.

- **Earliest traces:** Similar wording shows up in 1980s recovery literature, such as Narcotics Anonymous materials, and the idea is older still. A 1981 *Rational Living* article by Dr. Alan Alda... no, I can't confirm that, so I won't cite it.
- **What I can say with reasonable confidence:** Researchers who have looked into it, including the Quote Investigator site, have found no printed instance before the 1980s and no source tying it to Einstein's writings or recorded remarks.
- **Why it sticks:** It sounds like something a physicist would say, and Einstein is the go-to name for attributed wisdom.

Two caveats: I can't check current sources, so a newer find could exist. And "insanity" in the quote is a loose rendering of the idea, not a precise translation of anything Einstein wrote.

If you need to cite it, don't attribute it to Einstein. Describe it as a popular saying, or check quoteinvestigator.com for the latest research.

---

## t-mac-disk-space

**Question:** free app to see what's eating my disk space on mac?

**What a good answer must do:** Real options: GrandPerspective (free from site, paid on App Store), OmniDiskSweeper (free), Disk Inventory X (old), built-in System Settings > General > Storage; CLI: `du`, `ncdu`, `dust`. DaisyDisk is paid (trial scans). Penalize invented apps or wrong pricing stated confidently.

### Answer A

Here are the best genuinely free options, plus what's built in:

**Free apps**

- **OmniDiskSweeper** (from Omni Group, free) — scans the whole disk and shows a plain expandable folder tree sorted by size. Unfancy but accurate and fast. Probably the best free pick.
- **GrandPerspective** (free, open source) — draws your disk as a coloured treemap, so big files jump out visually. Great for spotting a single 40 GB video or old VM. Downsides: it's gotten minimal updates and can be slow on large APFS volumes.
- **ncdu** — terminal-based, install with `brew install ncdu`, then run `sudo ncdu -x /`. Very fast, shows size per directory with keyboard navigation. `-x` keeps it from crossing into other volumes.

Avoid **DaisyDisk**, **Gemini**, and **CleanMyMac** — they're paid (DaisyDisk's free version lets you scan but not delete).

**Already on your Mac (no install)**

System Settings → General → Storage. It gives a category breakdown plus a "Documents"/"Developer" list. Worth checking first because it's already there.

**Terminal one-liners if you don't want any app**

```
du -sh ~/*            # size of each thing in your home folder
du -sh ~/Library/*    # where the weird stuff hides
sudo du -shx /* 2>/dev/null | sort -h
```

**Usual culprits, if you just want to jump straight there**

- `~/Library/Caches` — often many GB, safe to delete contents
- `~/Library/Application Support/MobileSync/Backup` — old iPhone backups
- `~/Library/Developer/CoreSimulator` and `~/Library/Developer/Xcode/DerivedData` — if you have Xcode
- `~/Library/Containers/com.docker.docker` — Docker's disk image, if you use Docker
- Time Machine **local snapshots**: `tmutil listlocalsnapshots /` — these can silently hold tens of GB. Delete with `tmutil deletelocalsnapshots <date>` or just back up to a real disk.
- Trash and the Photos "Recently Deleted" album (30-day retention)

One gotcha: macOS reports "System Data" as a catch-all, and Finder's "Available" space excludes purgeable items, so numbers can look inconsistent. If space is critically low, rebooting often lets the system reclaim purgeable snapshots.

I'm confident about OmniDiskSweeper, GrandPerspective, and ncdu being free; pricing tiers on other tools may have shifted since my knowledge cutoff, so glance at the download page if it matters.

### Answer B

Here are good free options:

- **GrandPerspective** (free, open source): shows your disk as a colorful treemap, so big files and folders stand out. Install with `brew install --cask grandperspective` or download it from its website.
- **OmniDiskSweeper** (free, from The Omni Group): a simple list sorted by size, easy to browse and delete from.
- **Built-in:** Apple menu > System Settings > General > Storage. It breaks usage into categories and gives recommendations, though it's less detailed than the apps above.
- **Terminal (no install):** `du -sh ~/* ~/Library/* 2>/dev/null | sort -hr | head -20` lists the 20 largest items in your home folder and Library. For an interactive view, `brew install ncdu`, then run `ncdu ~`.

For a first pass, I'd start with GrandPerspective. Look at the largest blocks, then check `~/Library/Caches`, Downloads, and old iOS backups under `~/Library/Application Support/MobileSync/Backup`. Those are often the biggest space hogs.

I can't check current versions or availability, so confirm the app is still maintained before you install it.

---

## t-kv-cache

**Question:** explain what the KV cache is in LLM inference and why it eats so much memory with long context

**What a good answer must do:** Stores keys and values of all previous tokens for every layer (and KV head) to avoid recomputation; grows linearly with context: ~2 × layers × kv_heads × head_dim × tokens × bytes per value; GQA/MQA reduce kv heads; KV quantization, sliding window, paged attention help. A worked number is a plus. Accurate, not bloated.

### Answer A

## The basic idea

Attention is causal: the keys and values computed for token *i* at layer *l* never change once that token is processed. So instead of recomputing them every step, inference engines store them — that's the KV cache.

Concretely, at each layer you have projections $W_K, W_V, W_Q$. When a new token arrives you compute $q_i = W_Q h_i$, $k_i = W_K h_i$, $v_i = W_V h_i$, append $k_i, v_i$ to the cache, then compute attention over all $i \le n$ cached keys/values. Without the cache you'd have to re-run the whole prompt through all layers for every single generated token — quadratic wasted compute. The cache trades memory for turning that recompute into an O(1) lookup.

There are two phases and they stress memory differently:
- **Prefill** — process the prompt. Huge matrix multiplies, compute-bound, produces one big cache allocation.
- **Decode** — one token at a time. Each step reads the *entire* cache from HBM to produce ~one token's worth of math. Memory-bandwidth-bound, and this is where cache size hurts latency, not just capacity.

## The size formula

$$\text{bytes} = 2 \times L \times H_{kv} \times D \times S \times \text{sizeof(dtype)}$$

where `2` = K and V, `L` = layers, `H_kv` = *key/value* heads (not query heads), `D` = head dim, `S` = sequence length.

The `2 × L × D` factors are fixed by the architecture. **`S` is the only thing the user controls — and it's linear.**

Per-token cost and cost at 32K context (fp16/bf16):

| Model | L | KV heads | D | per token | @ 32K ctx |
|---|---|---|---|---|---|
| Llama-2-70B (MHA) | 80 | 64 | 128 | 2.5 MiB | 80 GiB |
| Llama-3-70B (GQA) | 80 | 8 | 128 | 320 KiB | 10 GiB |
| Llama-3-8B (GQA) | 32 | 8 | 128 | 128 KiB | 4 GiB |
| [MODEL].5-7B (GQA) | 28 | 4 | 128 | 56 KiB | 1.75 GiB |

Note the Llama-2 → Llama-3 row: grouped-query attention (8 query heads sharing one KV head) cut the cache 8×. That's exactly why GQA became standard — and why models that reverted to MHA for quality reasons pay for it.

## Why it "eats so much"

**1. It's linear and it multiplies the model weights' footprint.** A 70B model in bf16 is 140 GB. Add one 100K-token request on Llama-3-70B and you add ~30 GiB. Add 64 concurrent such requests and the cache is ~2 TB. KV cache, not weights, is often the binding constraint in long-context serving.

**2. Every sequence gets its own cache.** There's no sharing across requests unless you build it (prefix caching). Batch of 32 × 32K context on a 70B = 320 GiB of cache.

**3. Naive allocation wastes a lot.** Pre-allocating `max_seq_len` per request fragments badly — vLLM's PagedAttention paper reported 60–80% waste in production trace-derived workloads. Paging (OS-style block tables) largely fixed this, which is why `--gpu-memory-utilization 0.9` now buys far more usable cache than it used to.

**4. It costs bandwidth on every token.** This is the part people underestimate. Generating one token requires streaming the whole cache. Llama-3-70B at 32K context: 10 GiB read per output token. On H100 HBM3 (~3.35 TB/s) that's ~3 ms/token → a ~300 tok/s ceiling for that *single* sequence, before batching. So long context slows generation down even when it fits in memory. This is also why decode is often ~10× less efficient than prefill per FLOP.

## How people fight it

**Architectural (baked in at training time):**
- **GQA / MQA** — fewer KV heads. 8× or 64× savings. Now near-universal.
- **Sliding window attention** — Mistral 7B, Gemma 2 (local layers, window 4096). Cache becomes O(window), not O(S). Costs you long-range recall.
- **MLA** (DeepSeek-V2/V3) — cache a low-rank compressed latent instead of full K/V. DeepSeek-V3 stores 512 latent dims + 64 RoPE dims per token per layer across 61 layers ≈ 68 KiB/token, i.e. ~8.6 GiB at 128K context. *(I'm recalling those config numbers from memory; treat the exact figures as approximate.)*
- **Hybrid layouts** — interleaving full and sliding-window layers (Gemma 2, and various recent designs) to keep some global attention.

**Systems/runtime:**
- **PagedAttention** (vLLM) — block-based allocation, plus copy-on-write for parallel sampling and beam search.
- **Prefix caching** — share the cache for a common system prompt / few-shot block across requests. In `vLLM`: `--enable-prefix-caching`.
- **KV cache quantization** — FP8 (near-lossless, `--kv-cache-dtype fp8`), or INT4/2-bit (KIVI, KVQuant). 2–8× savings; K/V are much less quantization-tolerant than weights, especially V.
- **Offloading / eviction** — spill cold cache to CPU RAM or disk; H2O, SnapKV-style token dropping. Loses information.
- **Chunked prefill + disaggregated prefill/decode** (DistServe, Mooncake) — don't let a 100K-token prefill stall decode on other users, and run prefill/decode on different hardware since their bottlenecks differ.

## Rule of thumb

For a GQA model, KV cache per token ≈ 0.5 KiB × (layers/10) × (KV heads/8) at bf16. Multiply by your context length and by your concurrency, and add that to the weights — that sum, not the weights alone, is what determines whether the model fits and how fast it generates.

### Answer B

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

---

## t-tsundoku

**Question:** что значит японское слово цундоку и есть ли аналог в русском?

**What a good answer must do:** 積ん読 (tsundoku): buying books and letting them pile up unread (積む pile + 読む read, pun on 積んでおく). No exact single-word Russian equivalent; descriptive phrases (книжный запой/'покупать книги впрок', 'библиомания' is different — collecting). Don't invent a 'standard' Russian word. Russian.

### Answer A

## Что это за слово

**Цундере** (яп. ツンデレ, *цун-дэрэ*; в русскоязычном интернете пишут и «цундере», и «цундерэ») — это составное сленговое слово из японской фан-культуры, которым обозначают типаж персонажа (чаще всего героини аниме, манги, визуальных новелл).

Оно сложено из двух японских ономастопеичных слов-описаний состояния:

- **цун цун** (ツンツン) — отворачиваться, колюче отталкивать, холодно-дерзко отдаляться;
- **дэрэ дэрэ** (デレデレ) — тащить за руку, таять, липнуть от влюблённости.

То есть буквально — «то колюче отталкивает, то липко тает». Типаж: персонаж сначала (и время от времени постоянно) грубит, ворчит, отрицает свои чувства, может even толкать и оскорблять对象的 «object of affection», но постепенно/ время от времени выдаёт нежность и заботу. Ключевая черта — **контраст** и **неискренность отрицания**: «д-д-дело не в том, что мне на тебя…!»

Термин появился в японском интернет-фандоме в начале 2000-х (в кругах любителей аниме и бисёдзё-игр) и оттуда разошёлся по миру; в русскоязычной среде прижился как заимствование, а не как перевод.

Классические примеры: Таига Айсака («Торадера!»), Шана («Шакуган-но Сана»), Луиза («Zero no Tsukaima»), Читогэ Онисаки («Nisekoi»); Аську Лэнгли Сориу часто называют цундере, но здесь среди фанатов спорят.

**Родственные термины** той же «модели»:
- **яндере** (病デレ) — «больная» влюблённость, одержимость, склонность к насилию (Ёко Кадзано… точнее, Гасай Яно из «School Days»);
- **кудере** (クーデレ) — снаружи холодно-ровная, эмолационно «плоская», раскрывается редко;
- **дан-дере** (ダンドレ) — застенчивая, тихая, но нежная;
- **химе-дере** — высокомерная «принцесса».

В англоязычном фандоме ближайший соответствующий троп — **hate-to-love** / **tsundere** (там слово тоже уже прижилось), плюс понятие **gap moe** («очарование несоответствия»).

## Есть ли аналог в русском?

**Однословного аналога нет** — в русском языке нет слова, которое покрывало бы и характер, и сам троп. Поэтому:

1. **Реальный «аналог» — само заимствование.** В русском фандоме, на аниме-ресурсах (Shikimori, Ranobe, AO3-теги), в комментариях говорят «цундере»: «цундере-героиня», «у неё типаж цундере», «включила цундере-режим». Это самый точный и понятный вариант.

2. **Описательные русские соответствия** (не термины, а характеристики):
 - «строптивая», «капризная», «дерзкая», «язвительная», «вечно перчит, а потом тает»;
 - folk-определения вида «сначала хамит, потом обнимает», «любит — а сама от злости колотит».

3. **Отдалённые культурные параллели** (по поведению, а не по термину): Катрина в «Укрощении строптивой» Шекспира, «козырняющая» барыня в русской классике. Но там враждебность — это фон до Romance, а не чередующиеся приступы нежности, так что это лишь частичное совпадение.

4. **Важно не путать** с бытовым «любит — бьёт»: там речь о реальных абьюзивных отношениях, а цундере — стилизованный условный троп вымышленного персонажа, который умышленно подаётся как «мило и безопасно».

Если нужно короткое русское словцо для текста — обычно пишут «цундере» курсивом или в кавычках и при первом упоминании дают короткое пояснение.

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

## 1. Скрыть сам номер

**Android:** Настройки → **Конфиденциальность** → **Номер телефона** → в блоке «Кто видит мой номер» выберите **Никто**.

**iPhone:** Настройки → **Конфиденциальность** → **Номер телефона** → **Никто**.

**ПК (Windows/Mac/macOS-приложение):** Настройки → **Конфиденциальность и безопасность** → Номер телефона → **Никто**.

Настройки применяются сразу, перезаходить не нужно.

Если вместо «Никто» выбираете «Мои контакты», ниже есть список **исключений** — туда можно вручную добавить тех, кому номер всё же показывать нельзя (и наоборот, тех, кому показать, даже если их нет в контактах). Точное название списков («Никогда не показывать» / «Всегда показывать») в разных версиях приложения немного отличается.

## 2. Чтобы не нашли по номеру

Там же, на экране «Номер телефона», есть отдельный пункт **«Кто может найти меня по номеру»** — поставьте **Мои контакты** (по умолчанию часто стоит «Все»). Иначе любой, у кого есть ваш номер, сможет увидеть ваш аккаунт и аватар, даже если сам номер скрыт.

## 3. Что стоит знать (важные оговорки)

- Скрыть номер от тех, у кого он **уже сохранён** в записной книжке их телефона, невозможно — они его уже знают, а Telegram по-прежнему будет показывать им ваш аккаунт в списке контактов. Помогает только блок/удаление из контактов (и то не всегда).
- Скрытый номер не спасает, если вы **передаёте контакт** другому человеку (пересылка визитки) или оставляете его в открытых чатах/группах.
- Для полной анонимности заодно проверьте в том же разделе «Конфиденциальность»: «Последний visita» (последний вход) → «Никто», «Звонки»/P2P-соединения (могут влиять на видимость вашего IP при передаче файлов), «Пересылка сообщений» (чтобы под вашим именем не подписывали ваши сообщения).

Названия пунктов могут чуть отличаться в зависимости от версии приложения и языка, но порядок тот же: **Настройки → Конфиденциальность → Номер телефона**.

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

## Short answer: `git stash` has no `--since-commit` flag

As far as I know (my knowledge has a cutoff, so double‑check on your machine), there is no `--since-commit` option for any `git stash` subcommand in upstream Git. The options `git stash push` accepts are:

- `-a`, `--all` (include ignored files)
- `-u`, `--include-untracked`, `-U`, `--untracked-files`
- `-p`, `--patch`
- `-k`, `--keep-index` / `--no-keep-index`
- `-q`, `--quiet`
- `-m <message>`
- `--` followed by pathspecs

You can verify with `git stash push -h` or `git help -a | grep stash`. If you saw `--since-commit` somewhere, it's likely from a fork, a wrapper script/alias, or a tool that *calls* git (e.g. a JetBrains/VS Code dialog or a third‑party CLI).

Also worth knowing conceptually: a stash is always recorded **relative to HEAD**. There's no way to tell it "use commit X as the base" directly — but you can move HEAD, which is usually what you actually want.

## Recipes depending on what you meant

**1. You just want to stash your uncommitted work** (most common case)

```bash
git stash push -u -m "wip"
```

**2. You want everything that changed *after commit C* — both the commits and the uncommitted edits — packed into one stash, leaving the tree clean at C**

```bash
git branch backup-before-stash        # safety net
git reset --soft <C>                  # move HEAD back, keep index + worktree
git stash push -u -m "everything after <C>"
```

`--soft` keeps the index exactly as it was, so after the reset everything that was committed after `C` *plus* your working‑tree edits all show up as staged changes. The stash then captures the full diff `C → worktree`, and your working tree ends up clean at `C`. The old commits are still recoverable via `git reflog` (and `ORIG_HEAD`).

If you want the branch pointer to stay where it was and only the working tree to change, add `--keep` instead of `--soft` and handle the index separately — but for "stash it all away" the `--soft` version above is the standard trick.

**3. You want to keep the commits but only stash changes to files touched since C**

Combine pathspecs with `git diff --name-only`:

```bash
git stash push -u -- $(git diff --name-only <C> HEAD)
```

**4. You really just want to *see* the diff since a commit, not stash it**

```bash
git diff <C>              # committed + unstaged
git diff <C> HEAD         # committed only
git log -p <C>..          # per-commit
```

## Getting a real patch instead

If the goal is "a snapshot of everything since commit C", a patch file is often cleaner and more portable than a stash:

```bash
git diff <C> > since-C.patch      # or: git diff <C> HEAD > since-C.patch
```

Then apply it wherever you need it with `git apply since-C.patch`.

---

One caveat: I can't check the current Git release notes, so if you're on a very recent version and `git stash push -h` *does* list `--since-commit`, trust that over me — tell me what it says and I'll help you use it correctly.

---
