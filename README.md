# Déployer et superviser un service web sur AWS

**Abdelhak Rabehi** · Région Paris `eu-west-3` · Terraform · Ansible · Prometheus · Grafana

Que devient le trafic quand Nginx s’arrête sur l’un des deux serveurs web ? J’ai déployé deux instances EC2 dans deux zones de disponibilité et identifié chaque serveur dans sa page HTML. Après détection de la panne de WEB01, **WEB02 a servi les 100 requêtes du test**. Une fois WEB01 rétabli, les deux serveurs ont de nouveau répondu.

## Test de basculement

Chaque ligne correspond à une série de 100 requêtes HTTP successives envoyées au même Application Load Balancer (ALB).

| Phase | WEB01 | WEB02 | Capture du terminal |
|---|---:|---:|---|
| Deux cibles saines | 50 | 50 | [Avant la panne](docs/screenshots/06-avant.png) |
| Nginx arrêté sur WEB01, panne détectée | 0 | 100 | [Basculement](docs/screenshots/08-basculement.png) |
| Nginx relancé et WEB01 réintégré | 50 | 50 | [Retour au fonctionnement normal](docs/screenshots/09-retour.png) |

![L’ALB classe WEB01 comme indisponible et conserve WEB02 en service](docs/screenshots/07-web01-indisponible.png)

Ces mesures montrent que le service répond sur la cible restante après détection. Elles ne mesurent ni le délai de détection ni les erreurs éventuelles pendant la transition. Le partage exact à 50/50 est le résultat de ces essais.

<details>
<summary>Voir les deux pages Nginx et les contrôles de santé initiaux</summary>

| WEB01 · eu-west-3a | WEB02 · eu-west-3b |
|---|---|
| ![Page servie par WEB01](docs/screenshots/03-web01.png) | ![Page servie par WEB02](docs/screenshots/04-web02.png) |

![Les deux cibles répondent sur le port 80](docs/screenshots/05-cibles-saines.png)

</details>

## Architecture

```mermaid
flowchart TB
    client["Navigateur"] -->|HTTP| alb["Application Load Balancer"]
    subgraph a["eu-west-3a"]
        w1["WEB01 · Nginx"]
        mon["monitor01 · Grafana et Prometheus"]
        nat1["NAT A"]
    end
    subgraph b["eu-west-3b"]
        w2["WEB02 · Nginx"]
        nat2["NAT B"]
    end
    alb --> w1
    alb --> w2
    mon -.->|Collecte TCP 9100| w1
    mon -.->|Collecte TCP 9100| w2
    w1 -->|Sortie| nat1
    mon -->|Sortie| nat1
    w2 -->|Sortie| nat2
```

- **Terraform** crée le VPC, les deux sous-réseaux publics, les trois sous-réseaux privés, les routes et les groupes de sécurité. Les instances EC2 sont privées. L’ALB expose la page de démonstration en HTTP.
- **Ansible** récupère les identifiants EC2 et les IP privées depuis une sortie Terraform. Il utilise AWS Systems Manager (SSM) et un bucket S3 pour transférer les modules, sans ouvrir de port SSH entrant.
- **Prometheus** interroge Node Exporter toutes les 15 secondes sur les deux serveurs web et en local sur monitor01. Grafana consulte Prometheus sur le même hôte. Un tunnel SSM donne accès au tableau de bord.

La couche web est répartie entre deux zones. La supervision repose sur une seule instance et peut devenir indisponible si celle-ci tombe en panne.

<details>
<summary>Voir les instances et le bilan Ansible</summary>

![Deux t3.micro pour le web et une t3.small pour la supervision](docs/screenshots/01-instances-ec2.png)

![Aucun échec Ansible et aucun hôte inaccessible](docs/screenshots/02-ansible.png)

</details>

## Supervision des trois serveurs

![Grafana affiche les trois collecteurs joignables et le temps de fonctionnement](docs/screenshots/11-grafana.png)

**Deux indicateurs répondent à deux questions différentes.** L’ALB vérifie que Nginx sert une page HTTP. La requête PromQL `up{job="node-exporter"}` vérifie que Prometheus arrive à lire les métriques du système. Arrêter Nginx peut donc rendre WEB01 indisponible pour l’ALB tout en laissant Node Exporter joignable.

![CPU et mémoire des trois instances](docs/screenshots/12-cpu-ram.png)

<details>
<summary>Voir les cibles Prometheus, les disques et le trafic réseau</summary>

![Trois cibles Node Exporter disponibles](docs/screenshots/10-prometheus.png)

![Occupation de la partition racine et débits réseau](docs/screenshots/13-disque-reseau.png)

</details>

### Incident résolu pendant le déploiement

Grafana affichait « Sans données » alors que les trois services Node Exporter étaient actifs. La requête `up` renvoyait une liste vide. Le modèle Jinja2 `roles/prometheus/templates/prometheus.yml.j2` faisait zéro octet. Après correction et redéploiement sur monitor01, les trois séries ont renvoyé la valeur `1`. Ce diagnostic distingue la disponibilité de l’API Prometheus de la collecte effective des métriques.

## Reproduire le laboratoire

Depuis la racine du dépôt, avec Terraform, AWS CLI, Session Manager Plugin, Ansible, la collection `amazon.aws`, boto3 et botocore installés. Vérifier le compte, la région et les types EC2 avant de confirmer le déploiement. Les deux passerelles NAT, l’ALB et les instances peuvent générer des frais.

```bash
aws sts get-caller-identity
cd terraform
terraform init
terraform validate
terraform plan -out=tfplan
```

Après examen du plan, la commande suivante applique directement le plan enregistré.

```bash
terraform apply tfplan
terraform output -raw ansible_inventory > ../ansible/inventory.yml
cd ../ansible
ansible-inventory -i inventory.yml --graph
ansible all -i inventory.yml -m ansible.builtin.ping
```

Quand les trois hôtes répondent `pong`, lancer la configuration.

```bash
ansible-playbook -i inventory.yml site.yml
```

### Mesurer la répartition

Depuis `ansible/`, définir cette fonction Bash puis appeler `mesurer_repartition` à chaque phase. La boucle compte aussi les réponses sans identifiant reconnu.

```bash
ALB_DNS=$(terraform -chdir=../terraform output -raw alb_dns)
mesurer_repartition() {
  for i in {1..100}; do
    curl -fsS --max-time 5 "http://$ALB_DNS" |
      grep -oE 'WEB0[12]' || echo ERREUR
  done | sort | uniq -c
}
mesurer_repartition
```

Dans un laboratoire isolé, vérifier que les deux cibles sont saines. Arrêter Nginx uniquement sur WEB01, attendre que l’ALB signale son indisponibilité, puis refaire la mesure.

```bash
ansible web01 -i inventory.yml -b -m ansible.builtin.systemd_service -a 'name=nginx state=stopped'
```

Relancer Nginx même si la mesure échoue. Attendre le retour des deux cibles à l’état `Healthy` avant la dernière série.

```bash
ansible web01 -i inventory.yml -b -m ansible.builtin.systemd_service -a 'name=nginx state=started'
```

### Fin du laboratoire

Depuis `terraform/`, contrôler le plan de suppression avec `terraform plan -destroy`, puis utiliser `terraform destroy` si les ressources listées correspondent au laboratoire. Conserver l’état Terraform jusqu’à la fin du nettoyage. Exclure du dépôt les identifiants AWS, les fichiers d’état, les plans enregistrés et l’inventaire réel.
