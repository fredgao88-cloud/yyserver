#!/usr/bin/env bash
# 院内 DIP 在院患者定时巡检脚本（防重入锁 + 脱敏日志 + 可选钉钉推送）
# 推荐 crontab 配置（宿主机为 UTC 时区，北京时间 = UTC+8）：
#   每 15 分钟静默刷新看板快照（不推送钉钉，错开整点避免与 09:00 推送抢锁）：
#   5,20,35,50 * * * * /opt/hospital-agent/scripts/run_inpatient_scan.sh >> /opt/hospital-agent/logs/inpatient_scan.log 2>&1
#   每日北京时间早晨 09:00（UTC 01:00）执行一次巡检并推送钉钉机器人：
#   0 1 * * * /opt/hospital-agent/scripts/run_inpatient_scan.sh --notify >> /opt/hospital-agent/logs/inpatient_scan.log 2>&1

set -euo pipefail

LOCK_FILE="/tmp/hospital_agent_scan.lock"
CONTAINER_NAME="${API_CONTAINER_NAME:-hospital_agent_api}"

NOTIFY_FLAG=""
for arg in "$@"; do
  if [ "${arg}" = "--notify" ]; then
    NOTIFY_FLAG="--notify"
  fi
done

exec 9>"${LOCK_FILE}"
if ! flock -n 9; then
  echo "$(date '+%Y-%m-%d %H:%M:%S') [SKIP] 上一次在院巡检尚未结束，本次跳过"
  exit 0
fi

if [ -n "${NOTIFY_FLAG}" ]; then
  echo "$(date '+%Y-%m-%d %H:%M:%S') [START] 触发在院 DIP 定时巡检 (--notify)"
  CMD_ARGS="--notify"
else
  echo "$(date '+%Y-%m-%d %H:%M:%S') [START] 触发在院 DIP 静默快照刷新"
  CMD_ARGS=""
fi

if docker exec "${CONTAINER_NAME}" python -m tools.inpatient_scanner ${CMD_ARGS}; then
  echo "$(date '+%Y-%m-%d %H:%M:%S') [DONE] 在院 DIP 定时巡检完成"
else
  rc=$?
  echo "$(date '+%Y-%m-%d %H:%M:%S') [ERROR] 在院 DIP 定时巡检异常退出 code=${rc}"
  exit "${rc}"
fi
