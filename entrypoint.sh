#!/bin/sh

set -eu

MIMIC_MODEL="${MIMIC_MODEL:-TimeCapsule8,119}"
SET_PERMISSIONS="${SET_PERMISSIONS:-false}"
SHARE_NAME="${SHARE_NAME:-TimeMachine}"
CUSTOM_SMB_CONF="${CUSTOM_SMB_CONF:-false}"
SMB_PORT="${SMB_PORT:-445}"
CUSTOM_USER="${CUSTOM_USER:-false}"
TM_USERNAME="${TM_USERNAME:-timemachine}"
TM_GROUPNAME="${TM_GROUPNAME:-timemachine}"
TM_UID="${TM_UID:-1000}"
TM_GID="${TM_GID:-${TM_UID}}"
VOLUME_SIZE_LIMIT="${VOLUME_SIZE_LIMIT:-0}"
WORKGROUP="${WORKGROUP:-WORKGROUP}"
EXTERNAL_CONF="${EXTERNAL_CONF:-}"
HIDE_SHARES="${HIDE_SHARES:-no}"
PASSWORD="${PASSWORD:-}"
PASSWORD_FILE="${PASSWORD_FILE:-}"

password_var_or_file() {
  if [ -n "${PASSWORD}" ] && [ -n "${PASSWORD_FILE}" ]
  then
    echo "ERROR: PASSWORD and PASSWORD_FILE can not both be set. Please choose 1" >&2
    exit 1
  fi

  if [ -n "${PASSWORD_FILE}" ]
  then
    PASSWORD=$(cat "${PASSWORD_FILE}")
  else
    PASSWORD="${PASSWORD:-timemachine}"
  fi
}

set_password() {
  if [ "${PASSWORD}" = "timemachine" ]
  then
    echo "INFO: Using default password: timemachine"
  else
    echo "INFO: Setting password for ${TM_USERNAME}"
  fi

  printf '%s:%s\n' "${TM_USERNAME}" "${PASSWORD}" | chpasswd
}

samba_user_setup() {
  printf 'INFO: Samba - '
  smbpasswd -L -a -n "${TM_USERNAME}"
  printf 'INFO: Samba - '
  smbpasswd -L -e -n "${TM_USERNAME}"
  printf 'INFO: Samba - setting password\n'
  printf '%s\n%s\n' "${PASSWORD}" "${PASSWORD}" | smbpasswd -L -s "${TM_USERNAME}"
}

create_user_directory() {
  if [ ! -d "/opt/${TM_USERNAME}" ]
  then
    mkdir -p "/opt/${TM_USERNAME}"
  fi
}

createdir() {
  if [ ! -d "${1}" ]
  then
    echo "Creating ${1}"
    mkdir -p "${1}"
  fi

  if [ -n "${2:-}" ]
  then
    chmod "${2}" "${1}"
  fi
}

create_smb_user() {
  if [ -z "${TM_USERNAME}" ] || [ -z "${TM_GROUPNAME}" ] || [ -z "${PASSWORD}" ] || [ -z "${SHARE_NAME}" ] || [ -z "${TM_UID}" ] || [ -z "${TM_GID}" ]
  then
    echo "ERROR: Missing one or more of the following variables; unable to create user" >&2
    echo "  Hint: Is the variable missing or not set in ${USER_FILE:-the environment}?" >&2
    echo "  TM_USERNAME=${TM_USERNAME}" >&2
    echo "  TM_GROUPNAME=${TM_GROUPNAME}" >&2
    echo "  PASSWORD=$(if [ -n "${PASSWORD}" ]; then printf '<value redacted but present>'; fi)" >&2
    echo "  SHARE_NAME=${SHARE_NAME}" >&2
    echo "  TM_UID=${TM_UID}" >&2
    echo "  TM_GID=${TM_GID}" >&2
    exit 1
  fi

  if [ "${CUSTOM_USER}" != "true" ]
  then
    if grep -q -E "^${TM_GROUPNAME}:" /etc/group
    then
      echo "INFO: Group ${TM_GROUPNAME} exists; skipping creation"
    else
      echo "INFO: Group ${TM_GROUPNAME} doesn't exist; creating..."
      addgroup -g "${TM_GID}" "${TM_GROUPNAME}"
    fi

    if id -u "${TM_USERNAME}" >/dev/null 2>&1
    then
      echo "INFO: User ${TM_USERNAME} exists; skipping creation"
    else
      echo "INFO: User ${TM_USERNAME} doesn't exist; creating..."
      adduser -u "${TM_UID}" -G "${TM_GROUPNAME}" -h "/opt/${TM_USERNAME}" -s /bin/false -D "${TM_USERNAME}"
    fi

    set_password
    create_user_directory
  else
    echo "INFO: CUSTOM_USER=true; skipping user, group, and data directory creation; using pre-existing values in /etc/passwd, /etc/group, and /etc/shadow"
  fi

  if [ "${CUSTOM_SMB_CONF}" != "true" ]
  then
    echo "INFO: CUSTOM_SMB_CONF=false; generating [${SHARE_NAME}] section of /etc/samba/smb.conf..."
    cat >> /etc/samba/smb.conf <<EOF

[${SHARE_NAME}]
   fruit:aapl = yes
   fruit:time machine = yes
   fruit:time machine max size = ${VOLUME_SIZE_LIMIT}
   path = /opt/${TM_USERNAME}
   valid users = ${TM_USERNAME}
   browseable = yes
   writable = yes
   vfs objects = catia fruit streams_xattr
EOF
  elif [ -f "/etc/samba/smb.conf" ]
  then
    echo "INFO: CUSTOM_SMB_CONF=true; skipping generating smb.conf and using provided /etc/samba/smb.conf"
  else
    echo "ERROR: CUSTOM_SMB_CONF=true but you did not bind mount a config to /etc/samba/smb.conf; exiting." >&2
    exit 1
  fi

  samba_user_setup
  set_permissions
}

set_permissions() {
  if [ "${SET_PERMISSIONS}" = "true" ]
  then
    printf 'INFO: '
    chown -v "${TM_USERNAME}:${TM_GROUPNAME}" "/opt/${TM_USERNAME}"
    printf 'INFO: '
    chmod -v 770 "/opt/${TM_USERNAME}"
  else
    echo "INFO: SET_PERMISSIONS=false; not setting ownership and permissions for /opt/${TM_USERNAME}"
  fi
}

write_avahi_adisk_service() {
  echo "INFO: Avahi - adding the 'dk${1}', '${2}' share txt-record to /etc/avahi/services/smbd.service..."
  printf '    <txt-record>dk%s=adVN=%s,adVF=0x82</txt-record>\n' "${1}" "${2}" >> /etc/avahi/services/smbd.service
}

reset_user_variables() {
  TM_USERNAME=""
  TM_GROUPNAME=""
  PASSWORD=""
  SHARE_NAME=""
  VOLUME_SIZE_LIMIT=""
  TM_UID=""
  TM_GID=""
}

password_var_or_file

if [ "${CUSTOM_SMB_CONF}" != "true" ]
then
  echo "INFO: CUSTOM_SMB_CONF=false; generating [global] section of /etc/samba/smb.conf..."
  cat > /etc/samba/smb.conf <<EOF
[global]
   server role = standalone server
   workgroup = ${WORKGROUP}
   smb ports = ${SMB_PORT}
   unix password sync = yes
   log file = /var/log/samba/log.%m
   logging = file
   max log size = 1000
   security = user
   load printers = no
   access based share enum = ${HIDE_SHARES}
   hide unreadable = ${HIDE_SHARES}
   fruit:model = ${MIMIC_MODEL}
EOF
fi

createdir /var/lib/samba/private 700
createdir /var/log/samba/cores 700
createdir /run/dbus 755

echo "INFO: Avahi - generating base configuration in /etc/avahi/services/smbd.service..."
cat > /etc/avahi/services/smbd.service <<EOF
<?xml version="1.0" standalone='no'?><!--*-nxml-*-->
<!DOCTYPE service-group SYSTEM "avahi-service.dtd">

<service-group>
  <name replace-wildcards="yes">%h</name>
  <service>
    <type>_smb._tcp</type>
    <port>${SMB_PORT}</port>
  </service>
  <service>
    <type>_device-info._tcp</type>
    <port>9</port>
  <txt-record>model=${MIMIC_MODEL}</txt-record>
  </service>
  <service>
    <type>_adisk._tcp</type>
    <port>9</port>
    <txt-record>sys=adVF=0x100</txt-record>
EOF

if [ -z "${EXTERNAL_CONF}" ]
then
  write_avahi_adisk_service 0 "${SHARE_NAME}"
  create_smb_user
else
  if [ ! -d "${EXTERNAL_CONF}" ]
  then
    echo "ERROR: The value of EXTERNAL_CONF should be a directory mounted inside the container; ${EXTERNAL_CONF} was not found" >&2
    exit 1
  fi

  DK_NUMBER=0
  processed_conf=false

  for USER_FILE in "${EXTERNAL_CONF}"/*.conf
  do
    if [ ! -f "${USER_FILE}" ]
    then
      continue
    fi

    processed_conf=true
    echo "INFO: Loading values from ${USER_FILE}"
    reset_user_variables
    # shellcheck disable=SC1090
    . "${USER_FILE}"

    write_avahi_adisk_service "${DK_NUMBER}" "${SHARE_NAME}"
    create_smb_user

    DK_NUMBER=$((DK_NUMBER + 1))
  done

  if [ "${processed_conf}" = "false" ]
  then
    echo "ERROR: No .conf files found in ${EXTERNAL_CONF}" >&2
    exit 1
  fi
fi

echo "INFO: Avahi - completing the configuration in /etc/avahi/services/smbd.service..."
cat >> /etc/avahi/services/smbd.service <<'EOF'
  </service>
</service-group>
EOF

for pidfile in /run/samba/nmbd.pid /run/samba/smbd.pid /run/dbus.pid /run/avahi-daemon/pid
do
  if [ -f "${pidfile}" ]
  then
    echo "INFO: ${pidfile} exists; removing..."
    rm -v "${pidfile}"
  fi
done

printf 'INFO: entrypoint complete; executing: %s\n' "$*"
exec "$@"
