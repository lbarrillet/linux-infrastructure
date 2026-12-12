#!/bin/bash
#Commande to use : ssh root@<ip> 'bash -s' < deploiement.sh

set -e

NEW_HOSTNAME=""
ROOT_PASSWORD=""

# ==============================
# PARAMÈTRES FREEIPA
# ==============================

IPA_DOMAIN=""
IPA_SERVER=""
IPA_NTP=""
IPA_USER=""
IPA_PASSWORD=""

# ==============================
# VÉRIFICATION ROOT
# ==============================

if [[ $EUID -ne 0 ]]; then
    echo "Erreur : exécuter ce script en root."
    exit 1
fi

# ==============================
# CONFIGURATION HOSTNAME
# ==============================

if [[ -z "$NEW_HOSTNAME" ]]; then
    echo "Hostname invalide."
    exit 1
fi

echo "[2/6] Configuration du hostname..."

sed -i "s/$(hostname)/$NEW_HOSTNAME/g" /etc/hosts

hostnamectl set-hostname "$NEW_HOSTNAME"

# ==============================
# MISE À JOUR APT
# ==============================

echo "[3/6] Mise à jour APT..."
apt-get update

# ==============================
# INSTALLATION FREEIPA
# ==============================

echo "[4/6] Installation FreeIPA Client..."
apt-get install -y freeipa-client

# ==============================
# ENREGISTREMENT FREEIPA
# ==============================

echo "[5/6] Enregistrement FreeIPA..."

ipa-client-install \
    --domain="$IPA_DOMAIN" \
    --server="$IPA_SERVER" \
    --ntp-server="$IPA_NTP" \
    -p "$IPA_USER" \
    -w "$IPA_PASSWORD" \
    --mkhomedir \
    -U

# ==============================
# MOT DE PASSE ROOT
# ==============================

echo "Définition du mot de passe root..."

echo "root:$ROOT_PASSWORD" | chpasswd

unset ROOT_PASSWORD IPA_PASSWORD

# ==============================
# SUPPRESSION ANCIEN UTILISATEUR
# ==============================

echo "[6/6] Suppression de ansible-new..."
deluser --remove-home ansible-new || true


echo "=================================="
echo "Configuration terminée avec succès !"
echo "Hostname : $(hostname)"
echo "Domaine IPA : $IPA_DOMAIN"
echo "=================================="

echo "Redemarrage de la VM"

reboot