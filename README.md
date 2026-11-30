# 卡密验证 dylib（最终版，全链路已实测通过）

服务器：`https://km.47.254.47.138.nip.io`
应用密钥：`AK_0fcf4063e8755a56` / `SK_a2123252299cae65eb557b7cafb2303e8fb009a640a036eb`（已写死）

## 已实测通过的协议

### 1. 激活
```
POST /api/activate
{"appKey":"AK_...","appSecret":"SK_...","key":"<卡密>","deviceId":"<设备>","deviceName":"iPhone"}
→ {"ok":true,"data":{"token":"TK_...","expires_at":"...","remain_text":"59分59秒","hb_interval":30}}
→ {"ok":false,"error":{"code":"KEY_NOT_FOUND","message":"卡密不存在"}}
```

### 2. 心跳（30 秒）
```
POST /api/heartbeat
{"token":"TK_...","deviceId":"<设备>"}
→ {"ok":true,"data":{"status":"active","remain_ms":...,"next_heartbeat":30}}
```

### 3. 自动试用（一机一次，服务器自动发真卡）
```
POST /card/x/trial
{"udid":"<设备>"}
→ {"ok":1,"code":"16位真卡密","hours":1}
→ {"ok":0,"msg":"本机已试用过"}
```

### 4. 弹窗配置（后台可改）
```
GET /card/x/ui
→ {"ok":1,"data":{"title","subtitle","notice","pasteBtn","trialBtn","activateBtn","cancelBtn","trialEnabled","theme"}}
```

## 文件

| 文件 | 说明 |
|------|------|
| `KamiHeartbeat.h` | 公开头 |
| `KamiHeartbeat.m` | 激活 + 心跳 + 试用 + 持久化 |
| `KamiLicenseUI.m` | 弹窗：秒弹 + 粘贴 + 试用1小时 + 激活 |
| `KamiUIConfig.h/.m` | 从 `/card/x/ui` 拉弹窗配置 |
| `KamiEntry.m` | `+load` 秒弹入口 |
| `build.sh` | macOS 本地编译 |
| `.github/workflows/build.yml` | GitHub Actions 云编译 |
| `部署说明.md` | 服务器端配置记录 |

## 编译（无 Mac 走云端）

1. GitHub 新建仓库，上传整个 `kami-dylib` 目录
2. Actions 自动运行
3. 下载 Artifacts 里的 `KamiHeartbeat-dylib.zip`
4. 解压得到 `KamiHeartbeat.dylib`

## 注入

```
yololib [APP_EXECUTABLE] KamiHeartbeat.dylib
insert_dylib --all-yes --weak KamiHeartbeat.dylib [APP_EXECUTABLE]
```
放进 `.app/Frameworks/`，重签名。

## 客户体验

1. 打开 APP → **秒弹验证框**
2. 三个选择：
   - **粘贴** → 从剪贴板填卡密
   - **试用 1 小时** → 自动领卡并激活（一机一次）
   - **激活** → 用手里的卡密
3. 成功后心跳 30 秒，到期/封禁自动停用

## 功能开关

```objc
#import "KamiHeartbeat.h"
[KamiHeartbeat shared].onStatusChange = ^(KamiStatus s) {
    if (s == KamiStatusActive) { /* 开功能 */ }
    else { /* 关功能 */ }
};
```
