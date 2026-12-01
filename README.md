# 📌 Présentation Générale du Projet

## Contexte Métier
Une entreprise de e-commerce en forte croissance fait face à deux enjeux majeurs :
1. **La fragmentation des données :** Les ventes, les utilisateurs et les paiements sont stockés dans une base de données transactionnelle (OLTP) sous pression constante. Les requêtes d'analyse directement exécutées sur cette base ralentissent le site marchand.
2. **La fraude et la qualité des données :** L'entreprise subit des pertes financières liées à des transactions suspectes et à des erreurs de saisie (montants négatifs, doublons de commandes, profils clients incomplets).

## Objectif du Projet
Construire une plateforme de données moderne (*Modern Data Stack*) hébergée localement sous **Docker**. Elle doit automatiser l'extraction des données applicatives, les assainir, les structurer sous forme d'un Data Warehouse en étoile (*Star Schema*), valider leur qualité à chaque étape et isoler automatiquement les transactions frauduleuses ou aberrantes.

---

# 🧰 Outils et Langages Utilisés

* **Langages & Formats :** Python 3, SQL (PostgreSQL), YAML, Jinja, Markdown.
* **Conteneurisation & Infrastructure :** Docker, Docker Compose.
* **Orchestration :** Apache Airflow.
* **Transformation & Modélisation :** dbt (data build tool), modélisation dimensionnelle en étoile (*Star Schema*).
* **Qualité des Données & Alerting :** dbt Tests, Great Expectations, Webhooks (Slack / Discord) ou logs Airflow.
* **Versioning & CI/CD :** Git, GitHub, GitHub Actions.

---

# 🔄 Flux de Données : Entrées et Sorties par Étape

```text
[ Base Source OLTP (PostgreSQL) ]
                │
                ▼ (Extraction Batch quotidienne)
1. INGESTION BRUTE (Airflow)
                │
                ▼ [ Schéma raw : Données brutes au format original ]
2. COUCHE STAGING (dbt)
                │
                ▼ [ Schéma staging : Données nettoyées & typées ]
3. COUCHE ANALYTIQUE / MARTS (dbt)
                │
                ├──────────────────────────────────────┐
                ▼                                      ▼
    [ Schéma analytics : Modèle en étoile ]   [ Schéma security : Transactions suspectes ]
                │                                      │
                └──────────────────┬───────────────────┘
                                   ▼
4. SÉCURITÉ & QUALITÉ (Great Expectations & Airflow Alerting)
```

---

# 🛠️ Décomposition Détaillée Étape par Étape

## Étape 1 : Ingestion des Données Brutes (Raw Ingestion)
> **Description :** Extraction automatisée de la base transactionnelle source vers la zone d'atterrissage du Data Warehouse.

* **Entrées :**
  * Tables relationnelles OLTP dans la base PostgreSQL source : `orders`, `customers`, `payments`, `products`.
* **Traitements :**
  * Un DAG Airflow planifié (`01_raw_ingestion_dag`) se connecte à la base source, extrait l'intégralité ou les deltas quotidiens de données et les copie à l'identique dans le Data Warehouse.
* **Sorties :**
  * Tables du schéma `raw` dans le Data Warehouse (`raw.orders`, `raw.customers`, `raw.payments`, `raw.products`). Données intactes, non modifiées.

---

## Étape 2 : Nettoyage et Normalisation (Staging)
> **Description :** Première couche de transformation dbt visant à rendre les données exploitables et cohérentes.

* **Entrées :**
  * Tables du schéma `raw`.
* **Traitements :**
  * Cast des types de données (ex: conversion des chaînes de caractères en `TIMESTAMP` ou `NUMERIC`).
  * Renommage des colonnes selon une convention unifiée (ex: `cust_id` devient `customer_id`).
  * Gestion des valeurs nulles et dédoublonnage des identifiants via des fonctions fenêtres (`ROW_NUMBER() OVER (PARTITION BY id ORDER BY created_at DESC)`).
* **Sorties :**
  * Vues SQL dans le schéma `staging` (`stg_orders`, `stg_customers`, `stg_payments`, `stg_products`).

---

## Étape 3 : Modélisation Métier & Détection d'Anomalies (Marts / Core)
> **Description :** Transformation des vues nettoyées en un modèle dimensionnel (schéma en étoile) et génération de tables spécialisées.

* **Entrées :**
  * Vues du schéma `staging`.
* **Traitements :**
  * **Construction des Dimensions :** Assemblage des attributs des entités métiers (`dim_customers`, `dim_products`).
  * **Construction de la Table de Faits :** Calcul des métriques de vente dans `fct_orders` (délais de livraison, montant total HT/TTC, marge).
  * **Algorithme SQL de détection de fraude :** Création de la table `fct_suspicious_transactions` basée sur des règles métier :
    * Montant de transaction supérieur à 3 fois la moyenne historique du client.
    * Plus de 3 tentatives de paiement avec des cartes différentes dans un intervalle de 15 minutes.
    * Adresse de livraison incohérente ou pays de paiement à haut risque.
* **Sorties :**
  * Tables du schéma `analytics` (`dim_customers`, `dim_products`, `fct_orders`).
  * Table du schéma `security` (`fct_suspicious_transactions`).

---

## Étape 4 : Contrôle Qualité, Monitoring & Alerting
> **Description :** Validation automatisée de l'intégrité de la donnée avant diffusion.

* **Entrées :**
  * Tables des schémas `staging`, `analytics` et `security`.
* **Traitements :**
  * **Tests dbt :** Vérification de l'unicité (`unique`) et de la non-nullité (`not_null`) des clés primaires, ainsi que des contraintes d'intégrité référentielle (`relationships`).
  * **Tests Great Expectations :** Validation des bornes métier (ex: le prix d'un produit doit être > 0, le statut d'une commande doit appartenir à une liste définie).
  * **Alerting :** Si un test échoue ou si le nombre de transactions suspectes dépasse un seuil d'alerte, Airflow bloque la suite de l'exécution et déclenche une notification d'erreur.
* **Sorties :**
  * Rapports de validation HTML générés par Great Expectations.
  * Logs d'exécution et messages d'alerte (Slack/Discord Webhook ou logs d'erreur Airflow).
