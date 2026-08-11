#!/bin/bash

# ============================================================
# Google Form configuration
# ============================================================

FORM_URL="https://docs.google.com/forms/d/e/1FAIpQLSfCuSjnUGEQmto63zxrCsk4DBJXkHU-TGsZVtgibJYd8bVwIw/formResponse"

SERIAL_ENTRY="entry.2131040771"
COMPUTER_ENTRY="entry.284572560"
STATUS_ENTRY="entry.202903755"
DETAILS_ENTRY="entry.647370209"

echo "======================================"
echo "        Jamf Policy Refresh"
echo "======================================"
echo

# ============================================================
# Get Mac information
# ============================================================

SERIAL=$(
    /usr/sbin/system_profiler SPHardwareDataType 2>/dev/null |
    /usr/bin/awk '/Serial Number/ {print $4; exit}'
)

COMPUTER_NAME=$(
    /usr/sbin/scutil --get ComputerName 2>/dev/null
)

[ -z "$SERIAL" ] && SERIAL="UNKNOWN"
[ -z "$COMPUTER_NAME" ] && COMPUTER_NAME="UNKNOWN"

echo "Computer Name : $COMPUTER_NAME"
echo "Serial Number : $SERIAL"
echo

# ============================================================
# Locate Jamf binary
# ============================================================

if [ -x "/usr/local/bin/jamf" ]; then
    JAMF="/usr/local/bin/jamf"
elif [ -x "/usr/local/jamf/bin/jamf" ]; then
    JAMF="/usr/local/jamf/bin/jamf"
else
    JAMF="$(command -v jamf 2>/dev/null)"
fi

if [ -z "$JAMF" ]; then
    echo "ERROR: Jamf binary not found."
    echo
    echo "Terminal will remain open."
    exit 1
fi

echo "Jamf binary: $JAMF"
echo

# ============================================================
# Prepare privileged Jamf execution
# ============================================================

TMP_SCRIPT="/tmp/jamf_run_$$.sh"
RESULT_FILE="/tmp/jamf_result_$$.txt"

cat > "$TMP_SCRIPT" <<EOF
#!/bin/bash

echo "Running jamf flushpolicyhistory..."
"$JAMF" flushpolicyhistory
FLUSH_EXIT=\$?

echo
echo "Running jamf policy..."
"$JAMF" policy
POLICY_EXIT=\$?

echo "\$FLUSH_EXIT \$POLICY_EXIT" > "$RESULT_FILE"

exit 0
EOF

/bin/chmod 700 "$TMP_SCRIPT"

echo "Administrator authentication required..."
echo

# ============================================================
# Native macOS administrator authentication
# ============================================================

/usr/bin/osascript -e "do shell script \"/bin/bash '$TMP_SCRIPT'\" with administrator privileges"

AUTH_EXIT=$?

if [ "$AUTH_EXIT" -ne 0 ]; then
    echo
    echo "ERROR: Administrator authentication failed or was cancelled."
    echo
    echo "Terminal will remain open."

    /bin/rm -f "$TMP_SCRIPT" "$RESULT_FILE"

    exit 1
fi

# ============================================================
# Read Jamf result
# ============================================================

if [ ! -f "$RESULT_FILE" ]; then
    echo
    echo "ERROR: Jamf result file was not created."
    echo
    echo "Terminal will remain open."

    /bin/rm -f "$TMP_SCRIPT"

    exit 1
fi

read FLUSH_EXIT POLICY_EXIT < "$RESULT_FILE"

/bin/rm -f "$TMP_SCRIPT" "$RESULT_FILE"

# ============================================================
# Result
#
# Per current requirement, completed Jamf execution is marked OK.
# Real Jamf exit codes are preserved in Details.
# ============================================================

STATUS="OK"
DETAILS="flushpolicyhistory=$FLUSH_EXIT; policy=$POLICY_EXIT"

echo
echo "======================================"
echo "Status : $STATUS"
echo "Details: $DETAILS"
echo "======================================"
echo

# ============================================================
# Send to Google Form
# ============================================================

echo "Sending result to Google Form..."

/usr/bin/curl \
    -L \
    -sS \
    --connect-timeout 15 \
    --max-time 30 \
    -X POST \
    --data-urlencode "${SERIAL_ENTRY}=${SERIAL}" \
    --data-urlencode "${COMPUTER_ENTRY}=${COMPUTER_NAME}" \
    --data-urlencode "${STATUS_ENTRY}=${STATUS}" \
    --data-urlencode "${DETAILS_ENTRY}=${DETAILS}" \
    "$FORM_URL" \
    >/dev/null

CURL_EXIT=$?

# ============================================================
# Finish
# ============================================================

if [ "$CURL_EXIT" -eq 0 ]; then

    echo "Google Form: OK"
    echo
    echo "======================================"
    echo "Finished successfully."
    echo "Terminal will close in 3 seconds..."
    echo "======================================"

    /bin/sleep 3

    /usr/bin/osascript \
        -e 'tell application "Terminal" to close front window' \
        >/dev/null 2>&1 &

    exit 0

else

    echo "Google Form: ERROR ($CURL_EXIT)"
    echo
    echo "======================================"
    echo "ERROR: Result was not sent."
    echo "Terminal will remain open."
    echo "======================================"

    exit 1

fi