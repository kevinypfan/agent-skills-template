# 新 Mac 設定清單

把一台新 Mac 設成跟舊機一樣的開發環境，並選擇性地當成「放在遠端、沒接螢幕、斷電會自己回來」的機器。
步驟依實際設定一台 Apple Silicon Mac mini 的經驗整理（macOS 27），每節最後的「坑」是當時真的踩到的。

舊機上的操作寫「舊機」，新機上的寫「新機」。遠端操作新機用 `hc`（`hc exec --on <machine>`、`hc file write --on <machine>`），沒有 hc 時改成 SSH。

## 1. 先讓舊機連得進新機

1. 新機：系統設定 → 一般 → 共享 → 開啟「遠端登入」。
2. 把舊機的公鑰（`~/.ssh/id_ed25519.pub`）加進新機的 `~/.ssh/authorized_keys`（`~/.ssh` 權限 700、`authorized_keys` 權限 600）。
3. 兩邊比對指紋確認是同一把：`ssh-keygen -lf ~/.ssh/id_ed25519.pub`。
4. 要用 hc：`hc machine add` 加入新機（見 `hc --skill`）。

## 2. Homebrew（順便裝 Command Line Tools）

新機一開始沒有 git，`git --version` 只會跳出安裝 Command Line Tools 的視窗。直接裝 Homebrew 就好，它的安裝 script 會一起裝 Command Line Tools：

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

過程中要輸入密碼、按 Enter，需要互動終端：在新機前面、`ssh -t`，或 `hc run` 再 `hc attach`。裝完照提示把 `brew shellenv` 加進 `~/.zprofile`。

## 3. Shell：oh-my-zsh、theme、歷史補完

```sh
# 新機
RUNZSH=no CHSH=no sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended --keep-zshrc
git clone --depth 1 https://github.com/zsh-users/zsh-autosuggestions ~/.oh-my-zsh/custom/plugins/zsh-autosuggestions
```

- 不在 oh-my-zsh 官方 repo 的 theme（放在 `~/.oh-my-zsh/custom/themes/` 的單檔），從舊機複製過去。
- `~/.zshrc` 只放 `export ZSH="$HOME/.oh-my-zsh"`、`ZSH_THEME`、`plugins=(git zsh-autosuggestions)`、`source $ZSH/oh-my-zsh.sh`。舊機 `.zshrc` 裡各種工具的 PATH 等新機裝了那個工具再補，不要整份搬。
- 歷史紀錄：把舊機的 `~/.zsh_history` 接在新機原有的前面，權限 600。這只是複製一次，之後兩台各記各的。

坑：

- **`~/.local/bin` 要加在 `~/.zprofile`，不能只加在 `.zshrc`**。`claude`、`hc` 裝在這裡；hc 的背景程式只讀 login shell 的 export（`.zprofile`），只加在 `.zshrc` 的話，`hc run ... claude` 會報 `No such file or directory`。改完要重開機或重啟 hc 背景程式才生效。
- 舊機 `.zshrc` 裡如果有明碼 token，不要跟著搬，順便移出 `.zshrc`。
- 不要用打包整個 `~/.oh-my-zsh` 的方式搬：沒有 `.git` 就不能 `omz update`。新機沒有 git 時先做第 2 節。

## 4. 終端機：iTerm2、字型、Terminal.app

```sh
# 新機
brew install --cask iterm2
brew install --cask font-fira-mono        # 換成舊機 iTerm2 profile 用的字型

# 舊機：匯出設定
defaults export com.googlecode.iterm2 iterm2.plist
# 新機：先結束 iTerm2，再匯入
osascript -e 'quit app "iTerm"'
defaults import com.googlecode.iterm2 iterm2.plist

# Terminal.app 的預設 profile 跟舊機一樣（舊機用 defaults read 查）
defaults write com.apple.Terminal 'Default Window Settings' -string Basic
defaults write com.apple.Terminal 'Startup Window Settings' -string Basic
```

坑：

- 匯入時 iTerm2 要先結束，否則它關閉時會用記憶體裡的設定蓋掉。
- 字型沒裝，iTerm2 會默默換成別的字型。
- 背景顏色不一樣通常是終端機 app 或它的 profile 不同（例如新版 macOS 的 Terminal.app 預設是 `Clear Dark`），跟 zsh theme 無關。
- Herdr 的主題沒設定時跟著系統深淺色；兩台看起來不同時，先比對 `~/.config/herdr-app/settings.json`（例如 `zoom`）。

## 5. 開機就連上 Tailscale（停在登入畫面也連得上）

官網下載的 Standalone App（以及 App Store 版）要有人登入才會運作。要在登入畫面就連上，改用 Homebrew 的開源 `tailscaled`，讓它當系統服務跑。

這節要在新機前面或走區網 SSH 做：第 1 步刪掉舊紀錄的當下，透過新機原本 Tailscale 的連線就斷了。

1. 到 Tailscale 管理後台**先刪掉這台的舊紀錄**，不然新的會被取名為 `<name>-1`，原本的 MagicDNS 名稱就連不到了。
2. 移除 Standalone App：結束 App，在 **Finder** 把它拖到垃圾桶，系統詢問時確認移除延伸功能。
3. 新機：

   ```sh
   brew install tailscale
   sudo brew services start tailscale     # 寫入 /Library/LaunchDaemons，開機就啟動
   sudo tailscale up --hostname=<name>    # 印出登入網址，用任何瀏覽器登入
   ```

4. 管理後台：這台按 `...` → Disable key expiry，否則預設 180 天後要重新登入。
5. 驗證：重開機、不要登入，從舊機 `hc exec --on <name> -- uptime` 或 SSH 連得上就成功。

坑：

- 用 `rm` 刪 App 不會移除系統延伸功能（`systemextensionsctl list` 仍是 `activated enabled`）。補救：把 Standalone App 裝回來（不要登入、結束它），跑 `/Applications/Tailscale.app/Contents/MacOS/Tailscale configure sysext deactivate`，再用 Finder 刪 App，重開機後才會真的移除。Homebrew 版的 `tailscale configure sysext` 不能用（`requires the Standalone (.pkg installer) GUI build`）。
- 系統設定 → 網路 → VPN 裡可能殘留「Tailscale」項目：Standalone App 還在時可以先跑 `/Applications/Tailscale.app/Contents/MacOS/Tailscale configure mac-vpn uninstall`，App 已經刪了就手動刪。登入項目裡也可能殘留一個。
- `tailscale status` 提示 `--accept-routes is false`：只有新機要透過別台分享的網段連過去時才需要開。新機自己就在那個網段裡，或可能撞到公司網段時，不要開。

## 6. 斷電會自己回來的機器（不接螢幕）

```sh
sudo pmset -a sleep 0 autorestart 1
```

- `sleep 0`：桌機也會睡。預設是螢幕關掉後整台就睡，Tailscale 跟著斷。等同系統設定的「顯示器關閉時防止自動進入睡眠」。
- `autorestart 1`：斷電恢復後自動開機。

要讓 Docker 這類 App 開機後就跑，還要：

1. **關 FileVault**（`sudo fdesetup disable`，Apple Silicon 幾乎是即時的）。開著的話，斷電重開後會停在 FileVault 解鎖畫面，網路、Tailscale、SSH 都還沒啟動，要有人在現場輸密碼。代價是拿到機器的人讀得到硬碟；再加上第 2 點的自動登入，接上電源就是已登入的桌面，機器上的 VPN 金鑰、SSH key、`gh` token 都碰得到。只能靠閒置自動鎖定（系統設定 → 鎖定畫面）來補，放在別人碰得到的地方前要想清楚。
2. **開自動登入**：系統設定 → 使用者與群組 → 自動以此身分登入（FileVault 開著時這個選項會被擋）。

坑：

- **不要在登入後馬上鎖定螢幕**。試過用 LaunchAgent 在登入時跑 `pmset displaysleepnow` 並把鎖定設成「立即」，結果 OrbStack 一直等到有人解鎖才啟動 Docker 引擎。拿掉之後，開機自動登入時 Docker 就直接起來；之後閒置自動鎖定，已經在跑的 Docker、新開容器、外接碟、Tailscale、`claude -p` 都正常。
- **測試斷電要「開著時拔電源」**。先按關機再斷電復電，Mac 會記得是你自己關的，不會自動開機。
- 外接硬碟可能要有人登入後才掛載（未實測：設定時一直開著自動登入）。開了自動登入就不是問題；不開的話，先確認停在登入畫面時從遠端看得到 `/Volumes/...`。

## 7. Docker：OrbStack

```sh
brew install --cask orbstack
```

第一次開要在新機上走完設定（選 Docker、輸入密碼允許輔助程式），並確認 Settings → General 的「Start at login」有開。容器加 `--restart unless-stopped`（compose 寫 `restart: unless-stopped`），斷電重開後會自己回來。

- Docker 的資料放系統碟就好。外接碟可能比較晚掛上、線鬆了映像檔可能壞掉，小檔案大量讀寫時也比內建 SSD 慢。
- OrbStack 個人使用免費、公司用途要付費；Docker Desktop 對小公司免費。用在工作上之前，先到兩家官網確認授權條款。

## 8. 全部流量都走 VPN 時的 Tailscale

公司 OpenVPN 設定檔裡有 `redirect-gateway def1` 時，連上後所有流量都改走 VPN。這種情況下，**先連 OpenVPN 再連 Tailscale，Tailscale 會卡在連線中**（`failed to resolve "controlplane.tailscale.com"`，netcheck 顯示 `UDP: false`）。原因是 Tailscale 把自己的連線綁在實體網卡，而 VPN 的 `0/1`、`128.0/1` 路由讓這些連線查不到路由（`network is unreachable`）。

解法：複製一份 `.ovpn`，保留 `redirect-gateway def1`，加上這幾行，讓 Tailscale 自己的連線不走 VPN，其他流量照樣走：

```
# 控制伺服器、紀錄伺服器（官方公布的網段：https://tailscale.com/kb/1082/firewall-ports）
route 192.200.0.0 255.255.255.0 net_gateway
route 199.165.136.0 255.255.255.0 net_gateway
# 附近的 DERP 中繼站，一個 IP 一行
route <DERP IP> 255.255.255.255 net_gateway
```

中繼站 IP 沒有固定範圍，用這行查（地區代碼換成 `tailscale netcheck` 裡延遲最低的幾個）：

```sh
curl -s https://controlplane.tailscale.com/derpmap/default | jq -r '.Regions[] | select(.RegionCode | IN("hkg","tok")) | .Nodes[].IPv4'
```

- `net_gateway` 是「原本的網路」，換網路不用改；路由由 OpenVPN 連線時加、斷線時移除。連上後 `route -n get 192.200.0.103` 的 interface 要是實體網卡（例如 `en0`），不是 `utun`。
- 實測過先連 OpenVPN 再開 Tailscale、切換 Wi-Fi 後自動重連（OpenVPN Connect 3.8.1、Tailscale 1.104.7 Standalone）。OpenVPN Connect 3.9.0 起改用 Network Extension，第 5 節的開源 `tailscaled` 也還沒測。
- OpenVPN Connect 的 Google DNS Fallback 要關掉：server 沒推 DNS 時，它會把系統 DNS 換成 `8.8.8.8`。
- 不在同一個區網的裝置，直連可能建立不起來，會改走中繼站，速度較慢。
- 不要改用背景服務補 `route -ifscope` 路由：試過，切換 Wi-Fi 後舊路由失效卻還留著，連 DNS 都壞掉，整台像斷網。
- 也可以反過來只讓公司網段走 VPN（拿掉 `redirect-gateway`，改列 `route <公司 IP> <netmask>`）。但公司服務常靠 VPN 出口 IP 放行，要列的是那些服務的公網 IP，漏列就連不上。
- 家裡的區網路由比 VPN 的 `0/1` 更精確，所以 VPN 開著時，在家還是能用區網 IP SSH 進新機，可以當備援。

## 9. OpenVPN Connect 的設定檔

```sh
# 新機
brew install --cask openvpn-connect
APP="/Applications/OpenVPN Connect/OpenVPN Connect.app/Contents/MacOS/OpenVPN Connect"
"$APP" --accept-gdpr --skip-startup-dialogs
"$APP" --import-profile=<profile.ovpn> --name="<顯示名稱>" --username=<帳號>
"$APP" --list-profiles
```

- 舊機的設定檔在 `~/Library/Application Support/OpenVPN Connect/profiles/*.ovpn`，對應的名稱在同目錄 `config.json` 的 `persist:root` → `status.profiles`。
- `.ovpn` 裡有金鑰，匯入後把傳過去的那份刪掉。
- 已存的密碼不搬，第一次連線時在新機輸入。

## 10. Wi-Fi

- 同一個 Apple ID 的 Wi-Fi 會透過 iCloud 鑰匙圈同步，通常新機已經有了：先用 `networksetup -listallhardwareports` 查 Wi-Fi 的 Device（Mac mini 通常是 `en1`，筆電多半是 `en0`），再 `networksetup -listpreferredwirelessnetworks <device>`。
- 「自動加入」沒有 CLI 可以改，要在系統設定 → Wi-Fi → 已知網路 → `⋯` 裡關。也不建議直接刪掉網路，可能透過 iCloud 連舊機一起刪。
- 要從指令確認：`sudo plutil -p /Library/Preferences/com.apple.wifi.known-networks.plist`，看每個網路的 `AutoJoinDisabled`（不要用 `plutil -convert json`：這個檔案有日期欄位，轉 JSON 會失敗）。執行的程式要有「完全取用磁碟」權限，見第 12 節。

## 11. 本 repo 與 Claude Code

安裝前先把兩個個人設定放好，因為 `--apply` 當下就會讀、也會改它們：

1. 把舊機的 `~/.agents/conventions.local.md` 複製過去。裡面設了 `claude_settings: false` 的話，`--apply` 就不會碰 `~/.claude/settings.json`；晚一步複製，settings.json 會先被寫入。
2. 寫好 `~/.claude/CLAUDE.md`：只放跟機器無關的個人規則（例如回覆語言）；指向新機沒裝的工具的 `@import`（例如 `@RTK.md`）先別放。`--apply` 會在最後加一行 `@AGENT-ROLES.md`，之後改這個檔案時要保留那行。

```sh
mkdir -p ~/Project/side-project && cd ~/Project/side-project
git clone https://github.com/<owner>/agent-skills-template.git && cd agent-skills-template
git config core.hooksPath .githooks
bash scripts/install-global.sh             # dry-run，確認沒有衝突
bash scripts/install-global.sh --apply     # 沒裝 Codex 就加 --no-codex
```

- 要用 issue / PR 相關的 skill，還要 `brew install gh`、`gh auth login`。用 HTTPS clone 的話，`gh auth login` 選 HTTPS 就能 push；要改用 SSH remote，才需要把新機的 SSH key 加到 GitHub。
- 這個 repo 的位置不要搬：全域安裝是指向 working tree 的 symlink，搬了 skill、角色、status line 都會失效。真的要搬，先 `--uninstall`，搬完再 `--apply`。

## 12. 用 hc 遠端操作新機的坑

- **`hc exec` 和 `hc run` 是不同的程式在跑**：`hc exec` 由 `~/.local/bin/herdr-core` 啟動，`hc run` 開的 terminal 由 `~/.local/share/herdr-core/active/Herdr Core.app` 啟動。macOS 的「完全取用磁碟」權限要兩個都給，不然 `hc run` 裡連 `sudo` 都讀不到受保護的檔案。
- `hc exec` 不能輸入密碼。要 `sudo` 時用 `hc run --bg` 開 terminal，再請人 `hc attach` 進去輸入。
- `hc run ... claude` 在新的資料夾會停在「是否信任這個資料夾」的確認畫面（hc 顯示 `blocked`），要人去按。只是要確認 Claude Code 能用的話，改跑 `claude -p "..."`。
- 檢查遠端時要設時間上限：`hc exec --timeout 30` 管整個指令；裡面個別可能卡住的指令（例如 Docker 引擎還沒起來時的 `docker ps`）再用 `perl -e 'alarm 15; exec @ARGV' docker ps`，才不會一個卡住就拖垮整批檢查。走 SSH 時沒有 `--timeout`，全部靠 `perl alarm`。
- hc 連不上新機時，先檢查**自己這台**的 Tailscale（例如上面第 8 節的 VPN 問題），再改用區網 IP SSH 當備援。
