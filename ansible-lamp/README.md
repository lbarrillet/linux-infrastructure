# ⚙️ Ansible : déploiement automatisé de serveurs web LAMP

> **Type :** projet professionnel (automatisation d'infrastructure)
> **Environnement :** serveurs Debian 12 et 13, environnements de préproduction et de production
> **Outils :** Ansible, Apache, PHP, MariaDB, nftables, OpenSSH (SFTP)

---

## En bref, pour un recruteur

Installer un serveur web à la main prend du temps, et deux serveurs installés « à la main » ne sont jamais tout à fait identiques. J'ai donc écrit un ensemble de **playbooks Ansible** qui livrent, en une commande, un serveur web complet, **sécurisé et reproductible** :

- un serveur **Apache** où chaque site tourne sous son propre compte système ;
- la **version de PHP choisie** pour chaque site, de PHP 5.6 à PHP 8.5, pour faire vivre aussi bien des applications récentes que des applications anciennes ;
- une base de données **MariaDB** durcie, accessible uniquement depuis le serveur lui-même ;
- un **pare-feu** nftables et un accès **SFTP** restreint pour déposer les fichiers du site.

Ce que ce projet montre :

| Domaine | Compétences |
|---|---|
| **Automatisation (IaC)** | Découper un déploiement en rôles Ansible réutilisables, variabiliser par inventaire, rendre les tâches idempotentes (rejouables sans effet de bord) |
| **Administration Linux** | Installer et configurer Apache, PHP et MariaDB sur Debian, gérer les dépôts de paquets et les versions |
| **Sécurité** | Isoler les sites entre eux, durcir Apache et MariaDB, filtrer le réseau, protéger les secrets avec Ansible Vault |
| **Exploitation** | Séparer préproduction et production, valider chaque fichier de configuration avant de l'appliquer, rejouer une seule étape grâce aux *tags* |

---

## Ce que le playbook construit

Une fois le playbook lancé, chaque serveur ressemble à ceci :

```mermaid
flowchart LR
    V["Visiteurs"] -->|"HTTP 80<br/>(redirigé)"| A
    V -->|"HTTPS 443"| A
    W["Webmaster<br/>(réseaux autorisés)"] -->|"SFTP"| S["OpenSSH<br/>SFTP seul"]

    subgraph SRV["Serveur Debian"]
        FW["Pare-feu nftables"]
        A["Apache<br/>(mpm-itk)"] --> P["PHP<br/>version au choix"]
        P -->|"socket local"| M[("MariaDB<br/>127.0.0.1 seulement")]
        S --> D["/var/www/site<br/>propriétaire : compte du site"]
        A --> D
    end
```

Et voici comment un déploiement se déroule :

```mermaid
flowchart TB
    I["Inventaire<br/>(qui ? quel PHP ? quel pare-feu ?)"] --> PB["Playbook site.yml"]
    VA["Vault chiffré<br/>(mots de passe)"] --> PB
    PB --> R1["1. firewall<br/>nftables"]
    R1 --> R2["2. apache_static<br/>Apache, compte du site, SFTP"]
    R2 --> R3["3. php<br/>version choisie"]
    R3 --> R4["4. mysql<br/>MariaDB durcie + compte admin"]
```

---

## Mes choix techniques, et pourquoi

### Ansible plutôt que des scripts shell
Ansible décrit **l'état attendu** du serveur plutôt qu'une suite de commandes. On peut relancer le playbook autant de fois qu'on veut : il ne modifie que ce qui a changé. Il ne nécessite aucun agent sur les serveurs, seulement SSH.

### Des rôles séparés et des dépendances
Le projet est découpé en quatre rôles (`firewall`, `apache_static`, `php`, `mysql`). Chaque rôle déclare ce dont il a besoin : par exemple, PHP dépend d'Apache, qui dépend du pare-feu. Cela permet de réutiliser un rôle seul, par exemple pour un serveur qui n'héberge qu'un site statique.

### Un utilisateur par site avec Apache mpm-itk
Par défaut, tous les sites d'un serveur Apache tournent sous le même compte (`www-data`). Si un site est compromis, les autres le sont aussi. Avec le module **mpm-itk**, chaque site tourne sous **son propre utilisateur**, et son dossier lui appartient (droits `0750`). Un site ne peut pas lire les fichiers d'un autre.

### Plusieurs versions de PHP, choisies site par site
Certaines applications métier ne fonctionnent qu'avec d'anciennes versions de PHP. Le choix se fait dans l'inventaire, avec une simple variable :

- les versions fournies par Debian (PHP 8.2 sur Debian 12, PHP 8.4 sur Debian 13) sont utilisées en priorité ;
- les autres versions, de 5.6 à 8.5, viennent du **dépôt Sury**, la source recommandée par la documentation officielle de PHP.

Le playbook s'assure aussi qu'**une seule version** de PHP est active dans Apache, pour éviter les conflits lors d'un changement de version.

### Une base de données qui ne sort pas du serveur
L'équivalent de `mysql_secure_installation` est automatisé : comptes anonymes et base de test supprimés, MariaDB n'écoute que sur `127.0.0.1`, et le chargement de fichiers clients (`LOCAL INFILE`) est interdit. Ansible administre MariaDB par le **socket local**, sans mot de passe root qui circule.

### Un accès SFTP limité au strict nécessaire
Le compte du site peut déposer des fichiers en **SFTP uniquement** : pas de shell, pas de tunnel, et seulement depuis une liste de réseaux autorisés. Depuis n'importe où ailleurs, la connexion est refusée.

### Des secrets jamais en clair
Les mots de passe (comptes des sites, compte d'administration MariaDB) sont rangés dans un fichier **Ansible Vault chiffré**. Les tâches qui les manipulent sont marquées `no_log` pour qu'ils n'apparaissent jamais dans les journaux d'exécution.

### Valider avant d'appliquer
Une erreur dans la configuration SSH ou du pare-feu peut couper l'accès au serveur. Avant de remplacer un fichier, le playbook le fait vérifier par l'outil concerné (`sshd -t` pour SSH, `nft -c` pour le pare-feu). Si la vérification échoue, l'ancien fichier reste en place.

### Un Apache discret
Le fichier `apache2.conf` est durci : pas de version affichée dans les en-têtes ni les pages d'erreur (`ServerTokens Prod`, `ServerSignature Off`), pas de listing des dossiers, accès interdit aux fichiers `.htaccess`. Tout le trafic HTTP est redirigé vers HTTPS.

---

## Organisation du projet

```
ansible-lamp/
├── site.yml                    # Playbook principal
├── inventory/
│   ├── hosts                   # Serveurs, groupes (préprod / prod) et choix par serveur
│   └── group_vars/all/
│       └── vault.yml           # Secrets chiffrés (non publié)
└── roles/
    ├── firewall/               # nftables : modèles de règles par réseau
    ├── apache_static/          # Apache + mpm-itk, compte du site, vhost HTTPS, SFTP
    ├── php/                    # Une version de PHP au choix (Debian ou dépôt Sury)
    └── mysql/                  # MariaDB : installation, durcissement, compte d'administration
```

---

## Utilisation

### 1. Décrire les serveurs dans l'inventaire

Chaque ligne indique un serveur, son nom de site, le modèle de pare-feu et la version de PHP voulue. Les valeurs ci-dessous sont des exemples.

```ini
[lamp-preprod]
web-preprod ansible_host=192.0.2.10 site_hostname=preprod.example.com firewall_template=nftables_lab.conf.j2 php=deb-13_php8.4.yml

[lamp-prod]
web-prod ansible_host=192.0.2.20 site_hostname=www.example.com firewall_template=nftables_lab.conf.j2 php=sury_php7.4.yml
```

### 2. Renseigner les secrets dans le Vault

```bash
ansible-vault create inventory/group_vars/all/vault.yml
```

```yaml
# Exemple de contenu (valeurs fictives)
site_passwords:
  www.example.com: "changez-moi"
mariadb_admin_passwords:
  www.example.com: "changez-moi"
```

### 3. Lancer le déploiement

```bash
# Toute la préproduction
ansible-playbook -i inventory/hosts site.yml -e hosts=lamp-preprod --ask-vault-pass

# Tester sans rien modifier (mode simulation)
ansible-playbook -i inventory/hosts site.yml -e hosts=lamp-prod --ask-vault-pass --check --diff

# Rejouer uniquement la partie Apache
ansible-playbook -i inventory/hosts site.yml -e hosts=lamp-prod --ask-vault-pass --tags apache
```

> Prérequis : Ansible et les collections `community.mysql` et `community.general`
> (`ansible-galaxy collection install community.mysql community.general`), un accès SSH avec droits `sudo` sur les serveurs, et un certificat TLS déjà présent pour chaque site.

---

## Pistes d'amélioration

- Automatiser l'obtention des certificats TLS (Let's Encrypt / ACME) au lieu de les déposer à la main.
- Passer le pare-feu en politique « tout refuser sauf ce qui est autorisé ».
- Ajouter des tests automatiques des rôles avec Molecule.
- Remplacer `mod_php` par PHP-FPM, pour faire cohabiter plusieurs versions de PHP sur un même serveur.

---

## Références

- [Documentation officielle Ansible](https://docs.ansible.com/)
- [Ansible Vault](https://docs.ansible.com/ansible/latest/vault_guide/index.html)
- [Apache mpm-itk](http://mpm-itk.sesse.net/)
- [Dépôt PHP de Sury pour Debian](https://packages.sury.org/php/README.txt)
- [Recommandations de configuration d'un système GNU/Linux (ANSSI)](https://cyber.gouv.fr/publications/recommandations-de-securite-relatives-un-systeme-gnulinux)
