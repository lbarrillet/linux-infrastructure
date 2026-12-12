# 🖥️ Déploiement et maintien en condition de serveurs Debian sur VMware vSphere

> **Type :** projet professionnel (automatisation d'infrastructure, exploitation)
> **Environnement :** parc de machines virtuelles Debian (11, 12 et 13) hébergées sur VMware vSphere
> **Outils :** PowerShell / PowerCLI, Bash, Ansible, FreeIPA (SSSD), OpenSSH, rsyslog, SNMP / Observium, LVM

---

## En bref

Créer un nouveau serveur, ce n'est pas seulement cliquer sur « nouvelle VM » : il faut lui donner une adresse, un nom, des comptes, le rattacher à l'annuaire, sécuriser l'accès SSH, envoyer ses journaux au serveur central, le déclarer dans la supervision… puis le maintenir à jour pendant des années. Faites à la main, ces étapes prennent du temps et finissent toujours par diverger d'un serveur à l'autre.

J'ai donc construit une **chaîne de déploiement en trois temps** :

1. un script **PowerCLI** qui crée la VM dans vSphere à partir d'un modèle, avec son adresse IP fixe, son disque, ses processeurs et sa mémoire ;
2. un script **Bash** d'initialisation qui donne son nom au serveur et l'inscrit dans l'annuaire **FreeIPA** ;
3. une boîte à outils de **playbooks Ansible** qui appliquent la configuration standard (SSH durci, journaux centralisés, supervision, paquets) puis assurent le **maintien en condition de sécurité** : correctifs de failles (CVE), mises à jour de PHP, agrandissement de disques.

Ce que ce projet montre :

| Domaine | Compétences |
|---|---|
| **Virtualisation** | Piloter vSphere en ligne de commande (PowerCLI) : clonage depuis un modèle, personnalisation de l'OS, choix du cluster, de l'hôte ESXi, du datastore et du réseau |
| **Administration Linux** | Hostname, paquets, sysctl, LVM et partitions, services systemd, dépôts APT tiers |
| **Identité et accès** | Inscription des serveurs dans FreeIPA, clés SSH publiées par l'annuaire, connexion root et mots de passe interdits en SSH |
| **Exploitation** | Journaux centralisés (rsyslog), supervision SNMP (Observium), rotation des mots de passe locaux |
| **Sécurité** | Réaction rapide aux failles publiées : détection, contournement et vérification sur tout le parc en une commande |

---

## Le cycle de vie d'un serveur

```mermaid
flowchart LR
    subgraph C["1. Création"]
        PS["Script PowerCLI<br/>01-create-vm.ps1"] --> VC["vCenter<br/>clonage du modèle"]
        VC --> VM["Nouvelle VM<br/>IP fixe, CPU, RAM, disque"]
    end
    subgraph I["2. Initialisation"]
        SH["Script Bash<br/>02-initialisation.sh"] --> IPA["Hostname +<br/>inscription FreeIPA"]
    end
    subgraph F["3. Configuration standard (Ansible)"]
        A1["Paquets de base"] --> A2["SSH durci<br/>+ IPv6 désactivé"]
        A2 --> A3["Journaux vers<br/>le serveur rsyslog"]
        A3 --> A4["Supervision<br/>SNMP / Observium"]
    end
    subgraph M["4. Maintien en condition"]
        P1["Correctifs CVE"]
        P2["Mises à jour PHP"]
        P3["Extension de disque"]
        P4["Rotation des<br/>mots de passe"]
    end
    VM --> SH
    IPA --> A1
    A4 --> M
```

Une fois en place, chaque serveur s'intègre ainsi dans l'infrastructure :

```mermaid
flowchart TB
    ADM["Administrateur<br/>(poste Ansible)"] -->|"SSH (clé)"| SRV

    subgraph SRV["Serveur Debian"]
        SSHD["OpenSSH<br/>root interdit, clés seulement"]
        SSSD["SSSD<br/>client FreeIPA"]
        RS["rsyslog"]
        SN["snmpd<br/>lecture seule"]
    end

    SSHD -->|"clés publiques<br/>des utilisateurs"| SSSD
    SSSD -->|"comptes, groupes,<br/>Kerberos"| IPA[("Annuaire FreeIPA")]
    RS -->|"journaux"| LOG[("Serveur de journaux central")]
    OBS[("Observium")] -->|"interrogation SNMP"| SN
```

---

## Mes choix techniques, et pourquoi

### PowerCLI pour créer les VM
L'interface web de vSphere convient pour une VM, pas pour en créer régulièrement. Le script **clone un modèle Debian** déjà préparé et applique une **personnalisation d'OS** (adresse IP fixe, masque, passerelle) au moment du clonage. Il affiche les clusters, hôtes ESXi, datastores et dossiers disponibles pour que l'opérateur choisisse sans se tromper, puis ajuste le disque, le processeur, la mémoire et le réseau (VLAN) avant de démarrer la VM.

### Un script d'initialisation court, puis Ansible
L'inscription dans FreeIPA et le changement de nom doivent être faits une seule fois, au tout début, avant qu'Ansible puisse utiliser les comptes de l'annuaire. Un simple script Bash, lancé une fois en SSH, s'en charge. Il supprime ensuite le compte temporaire hérité du modèle de VM et redémarre le serveur. **Tout le reste est confié à Ansible**, qui peut être rejoué sur l'ensemble du parc.

### FreeIPA comme source unique des identités
Plutôt que de créer des comptes locaux sur chaque serveur, les utilisateurs et leurs **clés SSH** sont gérés dans l'annuaire FreeIPA. Le serveur SSH les récupère à la connexion via SSSD (`sss_ssh_authorizedkeys`). Quand quelqu'un quitte l'équipe, on désactive son compte une seule fois, et il perd l'accès à tous les serveurs.

### Un accès SSH durci et identique partout
La configuration SSH est déployée depuis un modèle commun : **connexion root interdite**, **authentification par mot de passe désactivée** (clés ou Kerberos uniquement). Un en-tête rappelle que le fichier est géré par Ansible, pour éviter les modifications manuelles qui seraient écrasées au prochain passage.

### Des mots de passe locaux aléatoires et différents par serveur
Les comptes locaux de secours (`root` et le compte d'administration) reçoivent un **mot de passe aléatoire de 16 caractères**, différent sur chaque serveur et stocké uniquement sous forme de hachage SHA-512. Une fuite sur un serveur ne donne donc pas accès aux autres.

### Journaux centralisés et supervision dès le premier jour
Chaque serveur envoie ses journaux au **serveur rsyslog central** : en cas d'incident, on peut les consulter même si le serveur est inaccessible ou compromis. Il est aussi déclaré automatiquement dans **Observium** (supervision SNMP en lecture seule : charge, mémoire, disques, matériel, durée de fonctionnement).

### Réagir vite aux failles de sécurité
Quand une faille est publiée, il faut souvent **appliquer un contournement** en attendant le correctif définitif. Chaque correctif est un playbook dédié, qui **détecte, corrige puis vérifie** :

- **CVE-2026-31431** (faille du noyau Linux dans l'interface cryptographique `algif_aead`) : un test détecte si le serveur est exposé, puis les modules concernés sont désactivés et bloqués au démarrage. Le playbook gère plusieurs familles de systèmes (Debian, Red Hat, Arch, Alpine…).
- **Faille « ssh-keysign »** : durcissement de `ptrace` (`kernel.yama.ptrace_scope = 2`), avec une vérification finale qui échoue si la valeur n'est pas appliquée.
- **Noyau et MPTCP** : mise à jour du noyau seul, **un serveur à la fois** (`serial: 1`) pour ne jamais toucher tout le parc en même temps, et désactivation persistante de MPTCP. Le redémarrage reste une décision humaine, planifiée avec les utilisateurs.

### Agrandir un disque sans arrêter le serveur
Après l'agrandissement d'un disque dans vSphere, Linux ne voit pas immédiatement la nouvelle taille. Un premier playbook **force la redétection des disques** et affiche, pour chacun, la taille avant et après. Un second étend la partition, le volume physique LVM puis le volume logique et son système de fichiers, **à chaud**.

---

## Organisation du projet

```
server-deploiement/
├── deploiement/
│   ├── 01-create-vm.ps1                       # Création de la VM dans vSphere (PowerCLI)
│   └── 02-initialisation.sh                   # Hostname, inscription FreeIPA, mot de passe root
├── config/                                    # Configuration standard (Ansible)
│   ├── package_apt_template.yml               # Paquets de base (outils, SSSD, open-vm-tools…)
│   ├── ssh_rules_template.yml                 # sshd_config durci + règles FreeIPA
│   ├── delete_ipv6.yml                        # Désactivation d'IPv6
│   ├── rsyslog.yml                            # Envoi des journaux au serveur central
│   ├── monitoring.yml                         # snmpd + déclaration dans Observium
│   ├── sury.yml                               # Dépôt PHP Sury selon la version de Debian
│   ├── php.yml                                # Inventaire : PHP présent ? quelle version ?
│   ├── password_policy_root.yml               # Mot de passe aléatoire pour root
│   ├── password_policy_sysadmin.yml           # Mot de passe aléatoire pour le compte d'admin
│   ├── synchro_vsphere-disk_after_extend.yml  # Redétection des disques après extension
│   └── lvm.yml                                # Extension partition + LVM + système de fichiers
├── patch/                                     # Maintien en condition de sécurité
│   ├── cve_copyfail.yml                       # CVE-2026-31431 (algif_aead)
│   ├── cve_sshkeysign.yml                     # ptrace_scope
│   ├── cve_patch_mtcp.yml                     # Noyau + désactivation MPTCP
│   └── php-update*.yml                        # Mise à jour de PHP (7.4, 8.2, 8.3, 8.4)
└── template/                                  # Fichiers de configuration déployés
    ├── sshd_config.j2, 04-ipa.conf.j2
    ├── disable-ipv6.conf.j2
    ├── rsyslog.conf.temp, snmpd.conf.j2
    └── sury-*.sources
```

---

## Utilisation

Les noms, adresses et domaines ci-dessous sont des exemples.

### 1. Créer la VM

Depuis un poste Windows avec le module VMware PowerCLI :

```powershell
# Le script se connecte au vCenter puis pose les questions une à une
.\deploiement\01-create-vm.ps1
#   Nom de la VM      : web-01
#   IP                : 192.0.2.30
#   Passerelle        : 192.0.2.1
#   Masque            : 255.255.255.0
#   Disque / CPU / RAM: 20 / 2 / 4
#   Cluster, ESXi, datastore, dossier et réseau : choisis dans les listes affichées
```

### 2. Initialiser le serveur

Renseigner les variables en tête du script (sans jamais l'enregistrer une fois rempli), par exemple :

```bash
NEW_HOSTNAME="web-01.example.com"
IPA_DOMAIN="example.com"
IPA_SERVER="ipa.example.com"
IPA_NTP="ntp.example.com"
IPA_USER="compte-inscription"
```

Puis l'exécuter à distance, sans le copier sur le serveur :

```bash
ssh root@192.0.2.30 'bash -s' < deploiement/02-initialisation.sh
```

### 3. Appliquer la configuration standard

```ini
# inventory/hosts (exemple)
[nouveaux]
web-01 ansible_host=192.0.2.30

[observium]
observium ansible_host=192.0.2.5
```

```bash
ansible-playbook -i inventory/hosts config/package_apt_template.yml -e hosts=nouveaux
ansible-playbook -i inventory/hosts config/ssh_rules_template.yml  -e hosts=nouveaux
ansible-playbook -i inventory/hosts config/rsyslog.yml             -e hosts=nouveaux
ansible-playbook -i inventory/hosts config/monitoring.yml          -e hosts=nouveaux
```


> Prérequis : VMware PowerCLI, Ansible avec les collections `community.general` et `ansible.posix`
> (`ansible-galaxy collection install community.general ansible.posix`), un modèle de VM Debian dans vSphere,
> un serveur FreeIPA, un serveur rsyslog et un serveur Observium joignables.

---
