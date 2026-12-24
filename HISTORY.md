# Tested Kernel NVR History

新しいものを上に追記。`check-new-kernel.sh` と `build-script/koji-candidates.sh` が未テスト NVR の判定に利用する。
日付はそのバージョン群のテストが通って commit / tag を打った日。

形式:
- `## YYYY-MM-DD (任意のメモ)` セクション
- セクション直下に `kernel-<NVR>` 形式で 1 行 1 NVR

判定ロジック:
- セクションのテキスト行(`##`/コメント/空行)以外、行頭 `kernel-` で始まる行を NVR とみなす。

## 2026-12-24 (7.4.0: 新系列。linux-tkg の 8 パッチの文脈ずれを修正、cjktty は 7.4-rc3 版、bigscreen-beyond は 7.3 版を流用。kernel-mock.sh -t / fc46×9フィーチャー成功)
kernel-7.4.0-59.fc46

## 2026-12-24 (7.3.11: パッチ修正なし。自動チェックと手動の再テストで全2NVR×9フィーチャーが一度は成功。fc44 の失敗はいずれも chroot 準備中の dnf5 upgrade 失敗で再実行)
kernel-7.3.11-200.fc44
kernel-7.3.11-300.fc45

## 2026-12-21 (7.3.10-1: BORE を linux-tkg 7.0.4 へ更新。7.3.10 の requeue_delayed_task 改名への追従は維持。kernel-mock.sh -t を 2 回実行し全2NVR×9フィーチャーが一度は成功。失敗は各回 1 件で、いずれも chroot 準備中の dnf5 upgrade 失敗)
kernel-7.3.10-200.fc44
kernel-7.3.10-300.fc45

## 2026-12-20 (7.3.10: requeue_delayed_entity の requeue_delayed_task への改名に追従し BORE を linux-tkg 7.0.3 へ更新。glitched-base と misc-additions を linux-tkg に同期、handheld の alc269.c と glitched-base の sched.h の文脈ずれ、bigscreen-beyond の drm_edid.c(上流の block_rev 追加)を修正。fc43 の候補は無し。kernel-mock.sh -t / 全2NVR×9フィーチャー成功)
kernel-7.3.10-200.fc44
kernel-7.3.10-300.fc45

## 2026-12-15 (7.3.9: handheld の net/bluetooth/hci_sync.c ハンク(hci_update_accept_list_sync に `bool resolve = true;` が追加され文脈変更)を修正、上流 CachyOS 版も 7.3.9 に適用不可。自動チェック(03:31)は worktree 作成失敗(/home の容量不足とみられる)のため手動で kernel-mock.sh -t。fc44 の 2 フィーチャーは chroot 準備中の dnf5 upgrade 失敗で再実行 / 全2NVR×9フィーチャー成功)
kernel-7.3.9-200.fc44
kernel-7.3.9-300.fc45

## 2026-12-07 (7.3.8: glitched-base の mm/page_alloc.c ハンク(fail/got_pg 周辺に check_retry_zonelist 追加)、add-gamesir-cyclone2 の xpad.c 末尾文脈、bigscreen-beyond の amdgpu_dm_connector.c 文脈を 7.3.8 に合わせ修正。fc43 の 7.3.8 は Koji にビルドが無いため対象外。kernel-mock.sh -t(4並列) / 全2NVR×9フィーチャー成功)
kernel-7.3.8-200.fc44
kernel-7.3.8-300.fc45

## 2026-12-01 (7.3.7: glitched-base の mm/page_alloc.c ハンク(can_retry_reserves の初期化子削除で文脈変更)と、handheld の net/bluetooth/hci_sync.c(hci_update_accept_list_sync が params 配列コピー方式に書き換えられたため suspend 時 accept list 除去チェックを新ループへ手移植、上流 CachyOS 版も 7.3.7 に適用不可)を 7.3.7 に合わせ修正。自動チェック(03:49)は Koji 登録前で「新規なし」だったため手動で kernel-mock.sh -t(8並列) / 全3NVR×9フィーチャー成功)
kernel-7.3.7-100.fc43
kernel-7.3.7-200.fc44
kernel-7.3.7-300.fc45

## 2026-11-24 (7.3.6: aufs の include/linux/fs/super_types.h ハンク(struct super_dev 追加で末尾文脈変更)と handheld の btusb.c→btusb_main.c(ファイル名変更)・dcn32_hwseq.c(dpp_base→dpp)を 7.3.6 に合わせ修正。auto-check.sh を NUM_PARALLEL=8 に戻し(pool 100G 拡張済み、8並列で pool 最大約58%)、コメント更新。自動チェック(03:35)は Koji 登録前で「新規なし」だったため手動で kernel-mock.sh -t / 全3NVR×9フィーチャー成功)
kernel-7.3.6-100.fc43
kernel-7.3.6-200.fc44
kernel-7.3.6-300.fc45

## 2026-11-19 (7.3.5: glitched-base の mm/page_alloc.c ハンク(__alloc_pages_slowpath の文脈変更)と handheld の alc269.c 2ハンク(enum 末尾・Minisforum V3 quirk)を 7.3.5 に合わせ修正。auto-check.sh を NUM_PARALLEL=5 に変更。mock の LVM pool を 50G→100G(メタデータ300M)に拡張。自動チェックは 8 並列で pool 90% 超過により fc43/fc44 が基盤エラー、手動で再テスト / 全3NVR×9フィーチャー成功)
kernel-7.3.5-100.fc43
kernel-7.3.5-200.fc44
kernel-7.3.5-300.fc45

## 2026-11-12 (7.3.4: CachyOS 7.3 パッチを再取得。handheld は hid/Makefile ハンク、rt-i915 は intel_crtc.c ハンクを手修正のまま維持。cjktty は fbcon.h/bitblit.c を 7.3.4 に合わせ修正、add-gamesir-cyclone2 は xpad.c を再生成。kernel-mock.sh に LVM pool 掃除(prune_lvm_pool)と NUM_PARALLEL 環境変数対応を追加。pool 90% 超過を避けるため NUM_PARALLEL=5 で実行 / 全3NVR×9フィーチャー成功)
kernel-7.3.4-100.fc43
kernel-7.3.4-200.fc44
kernel-7.3.4-300.fc45

## 2026-11-07 (7.3.3: linux-tkg の BORE 7.0.1 に更新(7.3/0001-bore.patch、get-tkg-patch.sh -d は CachyOS 版扱いで skip するため手動コピー)。他パッチ変更なし。fc43/fc44/fc45 は自動チェック(03:36)の後に Koji 登録されたため手動で kernel-mock.sh -t / 全3NVR×9フィーチャー成功(BORE更新前後とも))
kernel-7.3.3-100.fc43
kernel-7.3.3-200.fc44
kernel-7.3.3-300.fc45

## 2026-11-02 (7.2.15: パッチ変更なし。自動チェック(03:37)で fc44/fc45 passed、fc43 は Koji 登録が自動チェック後だったため手動で成功 / 全3NVR×9フィーチャー成功)
kernel-7.2.15-100.fc43
kernel-7.2.15-200.fc44
kernel-7.2.15-300.fc45

## 2026-10-31 (7.3.1 / 7.2.14: パッチ変更なし。自動チェック(03:36)で全NVR passed / 7.3.1-200.fc44, 7.3.1-200.fc45, 7.2.14-100.fc43, 7.2.14-200.fc44 の4NVR×9フィーチャー成功。7.3.0-65.fc46 も passed)
kernel-7.2.14-100.fc43
kernel-7.2.14-200.fc44
kernel-7.3.1-200.fc44
kernel-7.3.1-200.fc45

## 2026-10-30 (7.3.0: 新系列 7.3 の初期対応。tkg 7.3 / CachyOS 7.3 を取得。sysctl(fork.c・user_namespace.c)・rt-i915(intel_crtc.c)・handheld(hid/Makefile)・clear-patches/glitched-cfs/acs-overrides/OpenRGB(7.2版を流用)・glitched-base(bus_lock.c・sync_core.h)・bigscreen-beyond(amdgpu_dm_connector.c へ移動)を 7.3 に合わせて修正。config-patch.sh は変更なし、HID_MSI は Fedora 設定に取り込まれたため削除 / 7.3.0-200.fc45 のみ(fc43/fc44 は 7.2 系のまま) 9フィーチャー成功)
kernel-7.3.0-200.fc45

## 2026-10-27 (7.2.13: パッチ変更なし。自動チェック(03:42)の後に Koji 登録されたため手動で kernel-mock.sh -t 実行 / 全3NVR×9フィーチャー成功)
kernel-7.2.13-100.fc43
kernel-7.2.13-200.fc44
kernel-7.2.13-300.fc45

## 2026-10-22 (7.2.12: パッチ変更なし。自動チェックで fc43/fc45 passed、fc44 は Koji 登録が自動チェック後だったため手動で成功 / 全3NVR×9フィーチャー成功)
kernel-7.2.12-100.fc43
kernel-7.2.12-200.fc44
kernel-7.2.12-300.fc45

## 2026-10-16 (7.2.11: 上流 stable が hid-steam.c を再構成・wireguard tstamp_type 修正を取り込んだため追従。handheld の hid-steam.c を mainline 版に置換、xpad.c の context 修正、misc-additions から wireguard コミットを除去 / 全3NVR×9フィーチャー成功)
kernel-7.2.11-100.fc43
kernel-7.2.11-200.fc44
kernel-7.2.11-300.fc45

## 2026-10-12 (7.2.10: 上流パッチ再同期(CachyOS handheld/rt-i915/muqss-cachy/aufs v20260914、linux-tkg misc-additions)。handheld(hid/Makefile・alc269.c・amdgpu_dm.c)と rt-i915(intel_crtc.c)を 7.2.10 に合わせて修正 / 全3NVR×9フィーチャー成功)
kernel-7.2.10-100.fc43
kernel-7.2.10-200.fc44
kernel-7.2.10-300.fc45

## 2026-10-10 (7.2.9 の Fedora 再ビルド -101/-201/-301 に追従: パッチ変更なし。自動チェック(auto-check.sh)で fc43/fc45 passed、fc44 は 1 フィーチャーが一過性で failed → 手動再実行で成功)
kernel-7.2.9-101.fc43
kernel-7.2.9-201.fc44
kernel-7.2.9-301.fc45

## 2026-10-04 (7.2.9: パッチ変更なしで適用テスト全3NVR×9フィーチャー成功 / mock lvm_root_pv の postinit_updated スナップショット名衝突をプラグイン側で修正)
kernel-7.2.9-100.fc43
kernel-7.2.9-200.fc44
kernel-7.2.9-300.fc45

## 2026-09-27 (more-ISA-levels fix: X86_HAVE_PAE の Kconfig 循環依存を修正 / Copr %build 失敗の根本原因対応 / 全3NVR×9フィーチャー完走・失敗ゼロ確認)
kernel-7.2.8-100.fc43
kernel-7.2.8-200.fc44
kernel-7.2.8-300.fc45

## 2026-09-27 (more-ISA / handheld パッチ fix: 7.2.8 上流変更に追従 / 適用テストは -200.fc44 の %prep 1 フィーチャーのみ成功確認、残りは中断してリリース)
kernel-7.2.8-100.fc43
kernel-7.2.8-200.fc44
kernel-7.2.8-300.fc45

## 2026-09-25 (0001-handheld.patch fix: hci_core.c 追従 / 適用テストは -100.fc43 のみ完走、-200.fc44 / -300.fc45 は中断しリリース)
kernel-7.2.7-100.fc43
kernel-7.2.7-200.fc44
kernel-7.2.7-300.fc45

## 2026-09-16 (0001-handheld.patch fix: hid-asus.c 上流リファクタ追従)
kernel-7.2.6-100.fc43
kernel-7.2.6-200.fc44
kernel-7.2.6-300.fc45

## 2026-09-12
kernel-7.2.5-100.fc43
kernel-7.2.5-200.fc44
kernel-7.2.5-300.fc45

## 2026-09-08
kernel-7.2.4-100.fc43
kernel-7.2.4-200.fc44
kernel-7.2.4-300.fc45

## 2026-09-05 (7.2 系列に fc43/fc44 追加)
kernel-7.2.3-300.fc43
kernel-7.2.3-300.fc44

## 2026-09-03
kernel-7.2.3-300.fc45
kernel-7.1.13-100.fc43
kernel-7.1.13-200.fc44

## 2026-08-31 (7.2 系列に fc43 追加)
kernel-7.2.2-300.fc43

## 2026-08-29 (7.2 系列に fc44 追加)
kernel-7.1.12-100.fc43
kernel-7.1.12-200.fc44
kernel-7.2.2-300.fc44
kernel-7.2.2-300.fc45

## 2026-08-28
kernel-7.1.11-100.fc43
kernel-7.1.11-200.fc44
kernel-7.2.1-300.fc45

## 2026-08-22
kernel-7.1.10-100.fc43
kernel-7.1.10-200.fc44

## 2026-08-21
kernel-7.1.9-100.fc43
kernel-7.1.9-200.fc44

## 2026-08-18 (7.2 系列初導入 / fc46 は Copr 未対応のため保留)
kernel-7.2.0-61.fc45

## 2026-08-10
kernel-7.1.8-100.fc43
kernel-7.1.8-200.fc44

## 2026-08-07
kernel-7.1.7-100.fc43
kernel-7.1.7-200.fc44

## 2026-08-04
kernel-7.1.6-101.fc43
kernel-7.1.6-201.fc44

## 2026-07-29
kernel-7.1.5-101.fc43
kernel-7.1.5-201.fc44

## 2026-07-25
kernel-7.1.5-100.fc43
kernel-7.1.5-200.fc44

## 2026-07-23
kernel-7.1.4-104.fc43
kernel-7.1.4-204.fc44

## 2026-07-22
kernel-7.1.4-102.fc43
kernel-7.1.4-202.fc44

## 2026-07-19
kernel-7.1.4-100.fc43
kernel-7.1.4-200.fc44

## 2026-07-15
kernel-7.1.3-101.fc43
kernel-7.1.3-201.fc44

## 2026-07-05
kernel-7.1.3-100.fc43
kernel-7.1.3-200.fc44

## 2026-07-02
kernel-7.0.14-101.fc43
kernel-7.0.14-201.fc44
kernel-7.1.2-201.fc43
kernel-7.1.2-201.fc44

## 2026-06-28
kernel-7.0.14-100.fc43
kernel-7.0.14-200.fc44
kernel-7.1.2-200.fc43
kernel-7.1.2-200.fc44

## 2026-06-23
kernel-7.1.1-300.fc44

## 2026-06-20
kernel-7.0.13-100.fc43
kernel-7.0.13-200.fc44

## 2026-06-11
kernel-7.0.12-101.fc43
kernel-7.0.12-201.fc44

## 2026-05-28
kernel-7.0.10-101.fc43
kernel-7.0.10-201.fc44

## 2026-05-24
kernel-7.0.10-100.fc43
kernel-7.0.10-200.fc44

## 2026-05-22
kernel-6.19.14-108.fc42
kernel-7.0.9-105.fc43
kernel-7.0.9-205.fc44

## 2026-05-20
kernel-6.19.14-107.fc42
kernel-7.0.9-104.fc43
kernel-7.0.9-204.fc44

## 2026-05-18
kernel-7.0.9-100.fc43
kernel-7.0.9-200.fc44

## 2026-05-16 (7.0.8 / 6.19.14-104.fc42)
kernel-7.0.8-200.fc44
kernel-7.0.8-100.fc43
kernel-6.19.14-104.fc42

## 2026-05-15 (7.0.7 / cjktty patch fix)
kernel-7.0.7-200.fc44
kernel-7.0.7-100.fc43
kernel-6.19.14-103.fc42

## 2026-05-14 (7.0.6 / handheld.patch fix)
kernel-7.0.6-200.fc44
kernel-7.0.6-100.fc43

## 2026-05-09 (7.0.4 / 6.19.14-101)
kernel-7.0.4-200.fc44
kernel-7.0.4-100.fc43
kernel-6.19.14-101.fc44
kernel-6.19.14-101.fc43
kernel-6.19.14-101.fc42

## 2026-05-01 (7.0.3)
kernel-7.0.3-200.fc44
kernel-7.0.3-200.fc43

## 2026-04-28 (7.0.2)
kernel-7.0.2-200.fc44
kernel-7.0.2-200.fc43

## 2026-04-27 (7.0.1)
kernel-7.0.1-200.fc44
kernel-7.0.1-200.fc43

## 2026-04-24 (6.19.14 initial)
kernel-6.19.14-300.fc44
kernel-6.19.14-200.fc43
kernel-6.19.14-100.fc42
