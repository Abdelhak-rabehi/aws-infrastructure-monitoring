# AWS Infrastructure Monitoring

**Déploiement multi-AZ, test de basculement et supervision de trois instances EC2**  
Abdelhak Rabehi · Projet de Master 2 · AWS Paris (`eu-west-3`)

J’ai déployé deux serveurs Nginx dans deux zones de disponibilité et un serveur de supervision dans un sous-réseau privé. Pour vérifier le comportement du service en cas de panne, j’ai arrêté Nginx sur WEB01. Une fois la panne détectée par l’Application Load Balancer (ALB), **WEB02 a répondu aux 100 requêtes de la série de test**.

| Avant la panne | Après détection | Après rétablissement |
|:---:|:---:|:---:|
| 50 WEB01 · 50 WEB02 | 0 WEB01 · 100 WEB02 | 50 WEB01 · 50 WEB02 |
| [Mesure initiale](docs/screenshots/06-avant.png) | [Mesure du basculement](docs/screenshots/08-basculement.png) | [Mesure finale](docs/screenshots/09-retour.png) |

![Grafana affiche les trois cibles Node Exporter joignables et leur durée de fonctionnement](docs/screenshots/11-grafana.png)

**État du projet** — Le laboratoire a été déployé, testé puis supprimé pour limiter les coûts. Les captures documentent le déploiement réalisé. Le dépôt contient aussi un workflow de validation GitHub Actions.

[Architecture](#architecture) · [Déploiement](#déploiement) · [Basculement](#basculement) · [Supervision](#supervision) · [Diagnostic](#diagnostic) · [Intégration continue](#intégration-continue) · [Nettoyage](#nettoyage)

## Architecture

Terraform crée un VPC avec deux sous-réseaux publics, deux sous-réseaux privés pour le Web et un sous-réseau privé pour la supervision. Chaque zone possède sa propre passerelle NAT pour les connexions sortantes. L’ALB fournit un point d’entrée HTTP commun aux deux serveurs.

```mermaid
flowchart TB
    client["Visiteur"] -->|HTTP 80| alb["Application Load Balancer"]
    subgraph vpc["VPC • eu-west-3"]
        subgraph a["eu-west-3a"]
            w1["WEB01 · Nginx"]
            mon["monitor01 · Prometheus et Grafana"]
            na["NAT A"]
            w1 -->|Sortie| na
            mon -->|Sortie| na
        end
        subgraph b["eu-west-3b"]
            w2["WEB02 · Nginx"]
            nb["NAT B"]
            w2 -->|Sortie| nb
        end
        alb --> w1
        alb --> w2
        mon -.->|Collecte 9100| w1
        mon -.->|Collecte 9100| w2
    end
    admin["Ansible sous WSL"] --> ssm["AWS Systems Manager"]
    ssm -.->|Administration| mon
    ssm -.-> w1
    ssm -.-> w2
```

| Hôte Ansible | Zone | Instance | Services |
|---|---|---|---|
| `web01` | eu-west-3a | t3.micro | Nginx, Node Exporter |
| `web02` | eu-west-3b | t3.micro | Nginx, Node Exporter |
| `monitor01` | eu-west-3a | t3.small | Prometheus, Grafana, Node Exporter |

![Les trois instances EC2 en fonctionnement dans les deux zones de disponibilité](docs/screenshots/01-instances-ec2.png)

### Accès et sécurité

- Les trois instances Ubuntu 24.04 sont privées. L’ALB envoie le trafic HTTP vers les deux serveurs web sur le port 80. La page publique sert uniquement à la démonstration.
- L’agent SSM utilise un profil d’instance IAM associé à `AmazonSSMManagedInstanceCore`. Ansible administre les serveurs sans clé SSH et sans ouverture entrante du port 22.
- Un bucket S3 dédié, avec accès public bloqué et expiration des objets après un jour, sert aux transferts temporaires d’Ansible. L’état Terraform reste local.
- Prometheus interroge les deux hôtes web sur TCP 9100 et le collecteur local sur `127.0.0.1:9100`. Grafana accède à Prometheus sur `127.0.0.1:9090`. L’administration des interfaces passe par des tunnels SSM.

**Limites du laboratoire** — La redondance concerne la couche web. La supervision dépend d’une seule instance. Le test porte sur l’arrêt d’un service Nginx, sans simulation de perte complète d’une zone AWS.

### Organisation du dépôt

| Chemin | Contenu |
|---|---|
| `terraform/main.tf`, `network.tf`, `security.tf` | VPC, sous-réseaux, routes, passerelles et filtrage |
| `terraform/ec2.tf`, `iam.tf`, `s3.tf`, `alb.tf` | Instances, accès SSM, transferts et répartition de charge |
| `terraform/outputs.tf` | DNS de l’ALB, informations EC2 et inventaire YAML |
| `ansible/site.yml` et `ansible/roles/` | Orchestration des rôles `common`, `node_exporter`, `nginx`, `prometheus` et `grafana` |
| `ansible/roles/grafana/files/` | Source Prometheus, fournisseur de tableaux de bord et définition JSON |
| `.github/workflows/infra-ci.yml` | Validation Terraform et Ansible |
| `.github/scripts/check_monitoring.py` | Test de l’inventaire, du modèle Jinja2 et des panneaux |
| `docs/screenshots/` | Captures du déploiement et des essais |

## Déploiement

Les commandes sont prévues pour Bash sous Ubuntu ou WSL2. Les étapes 1 et 2 permettent de vérifier le code hors AWS. À partir de l’étape 3, utiliser un compte de laboratoire autorisé. Les deux NAT Gateway, les adresses IPv4 publiques, les instances et l’ALB peuvent générer des frais.

### 1. Préparer l’environnement

Sous Windows, le laboratoire utilise Ubuntu installé avec `wsl --install -d Ubuntu` depuis PowerShell. Dans Ubuntu, installer Git, Python et les dépendances Ansible. Pour une nouvelle copie du dépôt, disposer également de Terraform pour Linux, AWS CLI v2 et du plugin Session Manager.

```bash
sudo apt update
sudo apt install -y git curl unzip python3 python3-pip python3-venv
python3 -m venv ~/ansible-env
source ~/ansible-env/bin/activate
python -m pip install ansible boto3 botocore
ansible-galaxy collection install amazon.aws
terraform version
aws --version
session-manager-plugin --version
ansible --version
```

Cloner le projet si nécessaire. Pour une copie déjà présente, ouvrir directement son dossier.

```bash
git clone https://github.com/Abdelhak-rabehi/aws-infrastructure-monitoring.git
cd aws-infrastructure-monitoring
```

### 2. Contrôler le code avec les données fictives

Depuis la racine du dépôt, vérifier le formatage, les fournisseurs, le playbook et les fichiers de supervision.

```bash
terraform -chdir=terraform fmt -check -recursive
terraform -chdir=terraform init -backend=false -input=false
terraform -chdir=terraform validate
(
  cd ansible || exit 1
  ansible-inventory -i inventory.example.yml --graph
  ansible-playbook -i inventory.example.yml site.yml --syntax-check
  ansible-playbook -i inventory.example.yml site.yml --list-tasks
  python ../.github/scripts/check_monitoring.py
)
```

Le contrôle Python attend trois cibles et sept panneaux dans la version actuelle. L’inventaire fictif permet ces vérifications sans connexion aux instances.

### 3. Préparer le compte AWS et le plan Terraform

Vérifier le compte actif, les droits de création des ressources et les variables dans `terraform/variables.tf`. La session AWS doit aussi autoriser les connexions SSM et les transferts via le bucket S3. Dans ce laboratoire, le type retenu pour la supervision était `t3.small`.

```bash
export AWS_DEFAULT_REGION=eu-west-3
aws sts get-caller-identity
python -c "import boto3; boto3.client('sts').get_caller_identity(); print('Session Python valide')"
cd terraform
terraform init
terraform validate
terraform plan -out=tfplan
terraform show -no-color tfplan
```

Relire les créations, modifications et suppressions. Si la session ouverte avec `aws login` a expiré, la renouveler puis vérifier de nouveau l’identité. Le nombre de ressources à créer dépend de l’état existant.

### 4. Créer les ressources et générer l’inventaire

**La commande suivante crée des ressources AWS.** L’application d’un plan enregistré démarre sans nouvelle confirmation. Exécuter uniquement après examen du plan.

```bash
terraform apply tfplan
terraform output instances
aws ssm describe-instance-information --region eu-west-3 \
  --query 'InstanceInformationList[*].[InstanceId,PingStatus,PlatformName]' --output table
```

Comparer les identifiants retournés par Terraform aux trois instances `Online` dans SSM. Générer ensuite l’inventaire réel. Les identifiants EC2 servent à SSM et les adresses IP privées à Prometheus.

```bash
(umask 077 && terraform output -raw ansible_inventory > ../ansible/inventory.yml)
cd ../ansible
ansible-inventory -i inventory.yml --graph
ansible all -i inventory.yml -m ansible.builtin.ping
```

### 5. Configurer les trois machines

Après les trois réponses `pong`, lancer le playbook depuis `ansible/`.

```bash
ansible-playbook -i inventory.yml site.yml
```

Le rôle `common` prépare Ubuntu et `node_exporter` expose les métriques système. Le rôle `nginx` personnalise la page de chaque serveur. Sur `monitor01`, les rôles `prometheus` et `grafana` génèrent la configuration de collecte et chargent le tableau de bord.

![Bilan Ansible avec zéro échec et zéro hôte inaccessible sur les trois machines](docs/screenshots/02-ansible.png)

## Basculement

### 6. Identifier le serveur qui répond

Chaque page affiche le nom du serveur en majuscules. Cette différence permet d’attribuer chaque réponse HTTP à une cible du groupe.

| WEB01 | WEB02 |
|:---:|:---:|
| ![Page Nginx de WEB01](docs/screenshots/03-web01.png) | ![Page Nginx de WEB02](docs/screenshots/04-web02.png) |

Dans **EC2 → Target Groups → Targets**, vérifier les deux états `Healthy`. L’ALB teste le chemin `/` sur le port 80 et attend un code HTTP 200.

![Les deux cibles saines avant le test](docs/screenshots/05-cibles-saines.png)

Depuis `ansible/`, définir puis lancer cette fonction. Elle compte séparément les échecs HTTP et les pages sans identifiant reconnu.

```bash
ALB_DNS=$(terraform -chdir=../terraform output -raw alb_dns)
mesurer_repartition() {
  for i in {1..100}; do
    if page=$(curl -fsS --max-time 5 "http://$ALB_DNS/"); then
      case "$page" in
        *'<h2>WEB01</h2>'*) echo WEB01 ;;
        *'<h2>WEB02</h2>'*) echo WEB02 ;;
        *) echo PAGE_INATTENDUE ;;
      esac
    else
      echo ERREUR_HTTP
    fi
  done | sort | uniq -c
}
mesurer_repartition
```

### 7. Arrêter Nginx sur WEB01 et rétablir le service

Uniquement dans le laboratoire, après avoir vérifié que WEB02 est sain, arrêter le service sur WEB01. L’instance reste accessible par SSM.

```bash
ansible web01 -i inventory.yml -b -m ansible.builtin.systemd_service -a 'name=nginx state=stopped'
```

Attendre le passage de WEB01 à `Unhealthy`, puis relancer `mesurer_repartition`. L’ALB contrôle les cibles toutes les 30 secondes et attend deux échecs consécutifs pour retirer une cible du trafic.

![WEB01 est déclaré indisponible et WEB02 reste sain](docs/screenshots/07-web01-indisponible.png)

**Rétablir WEB01 même en cas d’échec de la mesure.**

```bash
ansible web01 -i inventory.yml -b -m ansible.builtin.systemd_service -a 'name=nginx state=started'
```

Attendre deux cibles `Healthy` puis répéter `mesurer_repartition`. Les trois séries en tête du README montrent le retour du trafic sur WEB01. Le partage exact à 50/50 est propre aux essais observés. Les mesures réalisées après détection ne permettent pas de quantifier les erreurs éventuelles pendant la transition.

## Supervision

### 8. Vérifier la collecte depuis monitor01

Depuis `ansible/`, interroger l’API de Prometheus via SSM.

```bash
ansible monitor01 -i inventory.yml -b -m ansible.builtin.command \
  -a "curl -fsS http://127.0.0.1:9090/api/v1/query?query=up"
```

Les trois séries `web01`, `web02` et `monitor01` ont renvoyé la valeur `1`. La capture montre les deux IP privées et le collecteur local.

![Trois cibles Node Exporter actives dans Prometheus](docs/screenshots/10-prometheus.png)

**Deux indicateurs répondent à deux questions différentes.** L’ALB mesure la disponibilité de la page Nginx. La métrique `up` indique si Prometheus peut lire les métriques de Node Exporter. Un serveur peut continuer à fournir ses métriques pendant une panne de Nginx.

### 9. Accéder aux interfaces par tunnel SSM

Dans un terminal Ubuntu ouvert à la racine du dépôt, exécuter ce bloc avec `PORT=3000` pour Grafana. Pour Prometheus, reprendre le bloc dans un second terminal avec `PORT=9090`.

```bash
PORT=3000
MONITOR_ID=$(terraform -chdir=terraform output -json instances |
  python3 -c "import json,sys; print(json.load(sys.stdin)['monitoring']['id'])")
aws ssm start-session --region eu-west-3 --target "$MONITOR_ID" \
  --document-name AWS-StartPortForwardingSession \
  --parameters "portNumber=$PORT,localPortNumber=$PORT"
```

Garder le terminal ouvert. Dans [Grafana](http://localhost:3000), changer le mot de passe initial à la première connexion et ouvrir **Tableaux de bord → AWS → EC2 • Supervision Linux**. Pour vérifier Prometheus, consulter [les cibles](http://localhost:9090/targets) ou [l’API](http://localhost:9090/api/v1/targets). Fermer chaque tunnel avec `Ctrl+C` à la fin du test.

### 10. Lire les métriques

Les sept panneaux couvrent la collecte, la durée de fonctionnement, le CPU, la RAM, la partition racine et les deux sens du trafic réseau. Les valeurs suivantes correspondent au dernier point visible de chaque capture.

| Hôte | CPU | RAM utilisée | Partition racine utilisée |
|---|---:|---:|---:|
| WEB01 | 0,46 % | 36,4 % | 26,4 % |
| WEB02 | 0,48 % | 37,2 % | 26,4 % |
| monitor01 | 2,41 % | 37,5 % | 27,4 % |

![Utilisation du processeur et de la mémoire par instance](docs/screenshots/12-cpu-ram.png)

<details>
<summary>Voir l’espace disque, le trafic réseau et les requêtes PromQL</summary>

![Partition racine et débits réseau entrants et sortants](docs/screenshots/13-disque-reseau.png)

**CPU utilisé par serveur**, en pourcentage sur deux minutes

```promql
100 * (1 - avg by (server) (
  rate(node_cpu_seconds_total{job="node-exporter",mode="idle"}[2m])
))
```

**Mémoire utilisée**, en pourcentage

```promql
100 * (1 - node_memory_MemAvailable_bytes{job="node-exporter"}
  / node_memory_MemTotal_bytes{job="node-exporter"})
```

</details>

## Diagnostic

| Symptôme observé | Diagnostic et correction |
|---|---|
| AWS refuse de créer le serveur de supervision | Le type initial était incompatible avec l’offre du compte. Après consultation des types éligibles, j’ai choisi `t3.small` et régénéré le plan. Il restait à créer le serveur et les deux associations au groupe cible. |
| Ansible signale un échec malgré une réponse HTTP 200 | La page affiche `WEB01` tandis que l’inventaire contient `web01`. J’ai séparé le contrôle HTTP du contrôle HTML et normalisé le nom avec le filtre Jinja2 `upper`. |
| Grafana affiche « Sans données » | Les trois agents étaient actifs et Prometheus répondait, mais `up` renvoyait une liste vide. Le modèle `prometheus.yml.j2` pesait zéro octet. Après correction et redéploiement ciblé, les trois cibles sont remontées. |

Pour reproduire le diagnostic du dernier incident depuis `ansible/`, vérifier le modèle, contrôler le fichier distant, puis relancer le playbook après correction.

```bash
wc -c roles/prometheus/templates/prometheus.yml.j2
ansible monitor01 -i inventory.yml -b -m ansible.builtin.command -a 'cat /etc/prometheus/prometheus.yml'
ansible-playbook -i inventory.yml site.yml --limit monitor01
```

## Intégration continue

Le workflow [Infrastructure CI](.github/workflows/infra-ci.yml) définit deux jobs parallèles sur Ubuntu. Les déclencheurs sont les envois sur `main`, les demandes de fusion vers `main` et le lancement manuel. Le workflow demande uniquement un accès en lecture au contenu du dépôt.

| Job | Contrôles |
|---|---|
| Terraform | `fmt -check -recursive -diff`, initialisation sans backend avec verrouillage des versions en lecture seule, puis `validate` |
| Ansible et supervision | Inventaire fictif, rendu Jinja2, vérification des cibles et des sources Grafana, syntaxe du playbook et affichage des hôtes et tâches |

Le [test Python](.github/scripts/check_monitoring.py) couvre directement l’incident de collecte. Il échoue si le modèle Prometheus est vide, si une cible ne correspond pas à son serveur ou si un panneau référence une source Prometheus inconnue. Le test local a validé trois cibles et sept panneaux et a rejeté un modèle vide.

La CI ne possède aucune clé AWS et n’exécute ni `plan` ni `apply`. Le déploiement reste manuel. Le résultat de chaque exécution est consultable dans l’onglet **Actions** du dépôt.

## Nettoyage

### 11. Supprimer les ressources du laboratoire

Fermer les tunnels et conserver les captures utiles. Depuis la racine, vérifier le compte et examiner le plan de suppression.

```bash
aws sts get-caller-identity
terraform -chdir=terraform plan -destroy
```

Si la liste correspond au laboratoire à supprimer, lancer la destruction et relire le récapitulatif avant confirmation. Le bucket de transfert est configuré avec `force_destroy` et son contenu sera supprimé.

```bash
terraform -chdir=terraform destroy
terraform -chdir=terraform state list
```

Une liste vide indique que cet état Terraform ne suit plus de ressources. Contrôler aussi dans la région AWS les NAT Gateway, les adresses Elastic IP, l’ALB, les instances et les volumes résiduels.

### 12. Préparer la publication

Conserver `terraform/.terraform.lock.hcl` et `ansible/inventory.example.yml` dans Git. Garder hors du dépôt l’inventaire réel, les secrets, les fichiers de variables privés, les états Terraform et les plans enregistrés.

```bash
git check-ignore -v terraform/tfplan terraform/terraform.tfstate \
  terraform/terraform.tfstate.backup ansible/inventory.yml
git status --short
git diff --cached --stat
```

Les captures publiées masquent les identifiants EC2 et le nom du poste. Les adresses privées du laboratoire restent visibles pour illustrer la collecte.

## Évolutions envisagées

- **Charge et alertes** — Documenter un essai CPU contrôlé sur WEB01, puis vérifier les transitions de l’alerte Grafana et le retour à la normale. Le seuil de 30 % a été prévisualisé. Le déclenchement reste à valider.
- **Disponibilité applicative** — Ajouter une sonde HTTP indépendante pour distinguer une panne Nginx d’une perte de collecte système.
- **Exploitation** — Étudier HTTPS avec ACM, un groupe Auto Scaling, la centralisation des journaux avec Loki et Alloy et un backend Terraform distant dédié.

