# Benchmark PCR Deduplication Tools

## 📋 Vue d'Ensemble

Ce projet permet de comparer les performances des outils de déduplication PCR pour fichiers FASTQ/FASTA. Il évalue la consommation mémoire, le temps d'exécution et l'efficacité de déduplication dans différents scénarios de compression.

### Outils Comparés

| Outil | Description | Input | Output |
|-------|-------------|-------|--------|
| **FDedup** | Outil Rust rapide et économe en mémoire | `.fastq`, `.fastq.gz` | `.fastq`, `.fastq.gz` |
| **Fastp** | Prétraitement FASTQ avec option dedup | `.fastq`, `.fastq.gz` | `.fastq.gz` (`.fastq` via stdout) |
| **Fastuniq** | Déduplication pour reads appariés | `.fastq` | `.fastq` |
| **Clumpify** | Tri et déduplication (BBMap suite) | `.fastq`, `.fastq.gz` | `.fastq`, `.fastq.gz` |

### Scénarios de Benchmark

| ID | Description | Input | Output |
|----|-------------|-------|--------|
| `cin_cout` | Compressé → Compressé | `.fastq.gz` | `.fastq.gz` |
| `cin_dout` | Compressé → Décompressé | `.fastq.gz` | `.fastq` |
| `din_cout` | Décompressé → Compressé | `.fastq` | `.fastq.gz` |
| `din_dout` | Décompressé → Décompressé | `.fastq` | `.fastq` |

### Tailles de Données

Les benchmarks sont exécutés sur des fichiers de : **5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100 GB**

---

## 🚀 Installation

### Prérequis

- **Pixi** : Gestionnaire de paquets (https://pixi.sh)
- **Slurm** : Pour l'exécution sur cluster HPC
- **Git** : Pour cloner le dépôt
- **Rust/Cargo** : Pour compiler FDedup (installé via Pixi)

### Setup Initial

```bash
# Cloner le dépôt
git clone <repository_url> bench_fdedup
cd bench_fdedup

# Installer les dépendances et setup complet
pixi run setup

# Ou étape par étape
pixi run install
pixi run build-fdedup
pixi run download-reference
```

### Vérification de l'Installation

```bash
# Vérifier que FDedup est compilé
ls -lh tools/fdedup/target/release/fdedup

# Vérifier le génome de référence
ls -lh resources/hg38.fa

# Lancer un dry-run pour valider le workflow
pixi run dry-run
```

---

## 📁 Structure du Projet

```
bench_fdedup/
├── pixi.toml                      # Configuration Pixi et tâches
├── config.yaml                    # Configuration du benchmark
├── Snakefile                      # Workflow Snakemake principal
├── README.md                      # Ce fichier
├── profiles/
│   └── slurm/
│       └── config.yaml            # Profil Slurm pour HPC
├── scripts/
│   ├── lib_metrics.sh             # Fonctions utilitaires de mesure
│   ├── wrap_fdedup.sh             # Wrapper pour FDedup
│   ├── wrap_fastp.sh              # Wrapper pour Fastp
│   ├── wrap_fastuniq.sh           # Wrapper pour Fastuniq
│   ├── wrap_clumpify.sh           # Wrapper pour Clumpify
│   ├── aggregate_results.py       # Agrégation des résultats
│   ├── plot_results.py            # Génération des graphiques
│   ├── activate.sh                # Script d'activation
│   └── activate_slurm.sh          # Activation spécifique Slurm
├── resources/
│   └── hg38.fa                    # Génome de référence HG38
└── results/
    ├── simulated_data/            # Données FASTQ générées
    ├── logs/                      # Logs d'exécution des outils
    ├── metrics/                   # Fichiers CSV de métriques
    │   └── consolidated_benchmark.csv
    └── plots/                     # Graphiques de comparaison
        ├── comparison_cin_cout.png
        ├── comparison_cin_dout.png
        ├── comparison_din_cout.png
        └── comparison_din_dout.png
```

---

## 🎯 Utilisation

### Commandes Disponibles

| Commande | Description |
|----------|-------------|
| `pixi run setup` | Installation complète (dépendances + build + référence) |
| `pixi run build-fdedup` | Compile FDedup depuis GitLab |
| `pixi run download-reference` | Télécharge le génome HG38 |
| `pixi run run` | **Benchmark complet sur Slurm** (production) |
| `pixi run run-local` | Test local avec petites tailles (5-15 GB) |
| `pixi run dry-run` | Vérification du workflow sans exécution |
| `pixi run unlock` | Débloquer Snakemake après un crash |
| `pixi run clean-locks` | Nettoyage manuel des locks |
| `pixi run aggregate` | Agréger les résultats existants |
| `pixi run plot` | Générer les graphiques |
| `pixi run clean-results` | Nettoyer les résultats (garde les logs) |
| `pixi run clean-all` | Reset complet du projet |
| `pixi run status` | Voir l'état des règles Snakemake |
| `pixi run dag` | Visualiser le DAG du workflow |
| `pixi run slurm-status` | Voir les jobs Slurm en cours |
| `pixi run slurm-cancel` | Annuler tous les jobs de benchmark |

### Exécution Typique

#### 1. Test Local (Recommandé pour Validation)

```bash
# Modifier config.yaml pour tester avec peu de tailles
# sizes_gb: [5, 10, 15]

pixi run run-local
```

#### 2. Benchmark Complet sur Cluster

```bash
# Soumettre le workflow sur Slurm
pixi run run

# Surveiller les jobs
watch -n 30 'pixi run slurm-status'
```

#### 3. Récupération Après Crash

```bash
# Si le workflow se bloque
pixi run unlock

# Reprendre l'exécution
pixi run run
```

#### 4. Génération des Rapports

```bash
# Les graphiques sont générés automatiquement à la fin
# Pour régénérer uniquement les plots
pixi run plot

# Consulter les résultats consolidés
cat results/metrics/consolidated_benchmark.csv
```

---

## ⚙️ Configuration

### `config.yaml`

```yaml
sizes_gb: [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100]

tools:
  - name: "fdedup"
    supports_cin: true
    supports_din: true
    supports_cout: true
    supports_dout: true
  - name: "fastp"
    supports_cin: true
    supports_din: true
    supports_cout: true
    supports_dout: false  # Workaround via stdout
  - name: "fastuniq"
    supports_cin: false   # Nécessite décompression
    supports_din: true
    supports_cout: false
    supports_dout: true
  - name: "clumpify"
    supports_cin: true
    supports_din: true
    supports_cout: true
    supports_dout: true

resources:
  max_ram_gb: 50
  max_ram_mb: 51200
  threads: 4
```

### `profiles/slurm/config.yaml`

```yaml
executor: slurm

default-resources:
  - mem_mb=51200
  - threads=4

slurm-account: "votre_compte"
slurm-partition: "votre_partition"
slurm-time: "03:00:00"
slurm-job-name: "bench_fdedup"
```

**⚠️ Important** : Modifiez `slurm-account` et `slurm-partition` selon votre environnement HPC.

---

## 📊 Résultats

### Fichiers de Sortie

| Fichier | Description |
|---------|-------------|
| `results/metrics/consolidated_benchmark.csv` | Toutes les métriques consolidées |
| `results/plots/comparison_*.png` | Graphiques par scénario |
| `results/logs/{tool}/` | Logs détaillés par outil |
| `results/summary.txt` | Résumé du benchmark |

### Format des Métriques

```csv
tool,size_gb,scenario,ram_gb,status,time_sec
fdedup,5,cin_cout,2.45,SUCCESS,120.5
fastp,5,cin_cout,3.12,SUCCESS,95.3
fastuniq,5,cin_cout,NaN,NOT_SUPPORTED,0
clumpify,5,cin_cout,4.87,SUCCESS,150.2
```

**Colonnes :**
- `tool` : Nom de l'outil
- `size_gb` : Taille du fichier d'entrée en GB
- `scenario` : Scénario de compression (cin_cout, etc.)
- `ram_gb` : Mémoire maximale utilisée (NaN si >50GB ou OOM)
- `status` : SUCCESS, FAILED, OOM_KILLED, NOT_SUPPORTED, TIMEOUT
- `time_sec` : Temps d'exécution en secondes

### Interprétation des Graphiques

Chaque scénario génère 2 graphiques :
1. **Mémoire vs Taille** : Consommation RAM en fonction de la taille d'entrée
2. **Temps vs Taille** : Temps d'exécution en fonction de la taille d'entrée

Une ligne rouge à **50 GB** indique la limite mémoire. Les points au-dessus sont marqués comme `NaN`.

---

## 🔧 Dépannage

### Problèmes Courants

#### 1. Workflow Bloqué (Lock)

```bash
pixi run unlock
# ou
pixi run clean-locks
```

#### 2. Jobs Slurm Échoués

```bash
# Vérifier les jobs
squeue -u $USER

# Annuler et relancer
pixi run slurm-cancel
pixi run run
```

#### 3. FDedup Non Compilé

```bash
pixi run build-fdedup
```

#### 4. Mémoire Insuffisante

Si les outils dépassent systématiquement 50 GB :
- Réduire les tailles dans `config.yaml`
- Augmenter `max_ram_mb` dans le profil Slurm (si disponible)

#### 5. Fichiers de Simulation Manquants

```bash
# Régénérer les données
rm -rf results/simulated_data/
pixi run run
```

#### 6. Erreur de Profil Slurm

Vérifiez que `profiles/slurm/config.yaml` contient les bons paramètres pour votre cluster :
- `slurm-account`
- `slurm-partition`
- `slurm-time`

---

## 🧪 Développement

### Ajouter un Nouvel Outil

1. Créer un wrapper dans `scripts/wrap_{outil}.sh`
2. Ajouter l'outil dans `config.yaml` → `tools`
3. Ajouter les dépendances dans `pixi.toml`
4. Mettre à jour la fonction `should_run_scenario` dans le Snakefile si nécessaire

### Modifier les Scénarios

Éditer `config.yaml` → `scenarios` pour ajouter/modifier des combinaisons input/output.

### Debug Local

```bash
# Exécuter une règle spécifique
snakemake results/metrics/fdedup/5GB_cin_cout.csv --cores 1 --use-conda

# Voir le DAG
pixi run dag
```

---

## 📝 Notes Techniques

### Simulation des Données

- **Outil** : ART-Illumina
- **Profil** : NovaSeq (HS25)
- **Longueur de read** : 150 bp
- **Génome de référence** : HG38 (Gencode v44)

### Mesure de Mémoire

- Utilise `/usr/bin/time -v` pour une mesure précise
- Limite stricte : **50 GB** (Slurm tue le job au-delà)
- Les dépassements sont marqués comme `NaN` dans les résultats

### Gestion OOM

- Si Slurm tue un job (OOM), une règle de récupération génère une ligne avec `NaN`
- Permet de continuer le benchmark sans interruption complète

---

## 📄 Licence

Ce projet est développé dans le cadre d'un stage M2 à l'Université de Montpellier.

**FDedup** : [GitLab](https://gitlab.etu.umontpellier.fr/rapha-l-ribes-m2-internship/fdedup.git)

**Fastp** : [GitHub](https://github.com/OpenGene/fastp)

**Fastuniq** : [SourceForge](https://sourceforge.net/projects/fastuniq/)

**Clumpify** : [BBMap](https://bbmap.org)

---

## 📞 Contact

Pour toute question ou problème, ouvrir une issue sur le dépôt ou contacter l'auteur du benchmark.

---

## 🙏 Remerciements

- Équipe de développement de FDedup
- Mainteneurs de Fastp, Fastuniq et BBMap
- Support HPC de l'Université de Montpellier

---

**Dernière mise à jour** : 2025
**Version** : 1.0.0