# Orvia Pay – Analyse des transactions et du risque client (LCB-FT)

> ⚠️ **Projet personnel à but pédagogique.** Orvia Pay est un établissement de paiement **fictif**. Toutes les données (clients, comptes, transactions, pays) sont **inventées** et ne reflètent aucune personne, entreprise ou liste officielle réelle.

## Contexte

Les établissements de paiement doivent surveiller les opérations de leurs clients pour détecter les situations atypiques pouvant relever du blanchiment de capitaux ou du financement du terrorisme (LCB-FT).

L'objectif de ce projet est de reproduire, sur une base de données fictive, le travail d'un analyste conformité : **détecter les opérations atypiques, analyser les alertes, réduire les faux positifs et restituer les résultats** dans un tableau de bord.

## Aperçu

![Tableau de bord Power BI](01_dashboard_powerbi.png)

## Données

Base SQL Server de **9 tables**, sur la période du 01/07/2025 au 30/06/2026 :

| Table | Contenu |
|---|---|
| `clients` | Personnes physiques et morales, revenus déclarés, statut PPE, niveau de risque |
| `kyc` | Revues KYC : pièces d'identité, justificatif de domicile, origine des fonds, statut |
| `beneficiaires_effectifs` | Bénéficiaires effectifs des personnes morales, % de détention, statut PPE |
| `comptes` | Comptes des clients (type, devise, statut) |
| `transactions` | Opérations (montant, sens, type, pays et nom de la contrepartie) |
| `pays` | Niveau de risque, liste de surveillance, sanctions (fictifs) |
| `secteurs` | Secteurs d'activité et niveau de risque |
| `scenarios` | Les 8 scénarios de détection et leurs seuils |
| `alertes` | Alertes générées, score, statut et commentaire de l'analyste |

**Volumétrie :** 805 clients, 1 568 revues KYC, 172 bénéficiaires effectifs, 1 038 comptes, 38 408 opérations, 37 pays et 16 secteurs.

## Les 8 scénarios de détection

| Code | Scénario | Règle |
|---|---|---|
| SC01 | Fractionnement des dépôts espèces | ≥ 3 dépôts espèces en 10 jours, total ≥ 10 000 € |
| SC02 | Montant unitaire important | Opération ≥ 50 000 € |
| SC03 | Hausse brutale de l'activité | Crédits du mois ≥ 5 × ceux du mois précédent (fonction `LAG`) et ≥ 10 000 € |
| SC04 | Incohérence revenus / activité | Crédits sur 12 mois ≥ 3 × revenu annuel déclaré et ≥ 20 000 € |
| SC05 | Compte de passage | Crédit ≥ 10 000 € renvoyé par virement international (85 à 100 % du montant) sous 3 jours |
| SC06 | Pays sous sanctions | Toute opération avec un pays sous sanctions (fictif) |
| SC07 | Pays à vigilance renforcée | Opération ≥ 1 000 € avec un pays à risque élevé |
| SC08 | KYC non conforme et activité significative | Dernière revue KYC incomplète, expirée ou échue (ou absente) et crédits au T2 2026 ≥ 10 000 € |

## Méthode

1. **Création de la base** et chargement des données (`01_creation_base.sql`).
2. **Mise en œuvre des 8 scénarios** en T-SQL (`02_scenarios_detection.sql`) : jointures, CTE, fonctions de fenêtre (`LAG`, `ROW_NUMBER`).
3. **Contrôle des résultats** par un croisement SQL / Excel, pour vérifier que chaque scénario remonte bien les bonnes opérations.
4. **Scoring et priorisation** : chaque scénario donne un score (de 20 à 50 points) ; les scores sont additionnés par client pour classer les dossiers en Priorité 1 (≥ 100), Priorité 2 (≥ 50) ou Priorité 3.
5. **Ajustement d'un scénario** qui générait trop de faux positifs (SC05, voir Résultats).
6. **Restitution** dans un tableau de bord Power BI.

## Résultats

- **142 alertes** générées et analysées.
- Le scénario **SC05 (compte de passage)**, dans sa première version (tout débit ≥ 80 % sous 3 jours), touchait **118 clients**, presque tous non pertinents. En ne retenant que les fonds renvoyés **à l'international** pour 85 à 100 % du montant, il n'en touche plus que **15**.
- Tableau de bord Power BI : indicateurs clés, évolution mensuelle, filtres (fichier `OrviaPay_Dashboard_AML.pbix`, à ouvrir avec Power BI Desktop, gratuit).

## Outils

SQL Server (T-SQL), SSMS, Excel (tableaux croisés dynamiques, Power Query), Power BI.

## Ce que j'ai appris

- Traduire une règle de conformité en requête SQL précise.
- Vérifier qu'un indicateur mesure bien ce qu'il doit mesurer avant de s'y fier.
- Trouver l'équilibre entre détecter les vrais risques et limiter les faux positifs.

## Fichiers du dépôt

| Fichier | Contenu |
|---|---|
| `README.md` | Présentation du projet |
| `01_creation_base.sql` | Création et remplissage de la base `OrviaPay` (9 tables) |
| `02_scenarios_detection.sql` | Requêtes T-SQL des scénarios, génération des alertes, scoring et priorisation |
| `SQL+EXCEL.xlsx` | Contrôle croisé des résultats SQL sous Excel |
| `OrviaPay_Dashboard_AML.pbix` | Tableau de bord Power BI (à ouvrir avec Power BI Desktop, gratuit) |
| `01_dashboard_powerbi.png` | Capture du tableau de bord Power BI |
| `02_requete_sql.png` | Capture d'une requête de détection dans SSMS |
| `03_liste_revue_excel.png` | Capture de la liste de revue des alertes sous Excel |

## Lancer le projet

1. Ouvrir SQL Server Management Studio (SSMS).
2. Exécuter `01_creation_base.sql` (F5) : la base `OrviaPay` est créée et remplie.
3. Exécuter `02_scenarios_detection.sql` : les alertes sont générées, puis classées par priorité.
4. Ouvrir `OrviaPay_Dashboard_AML.pbix` avec Power BI Desktop pour consulter le tableau de bord.

---

**Auteur :** Babacar Ba – Étudiant en Master 2 Monnaie, Banque, Finance (Gestion des Risques Financiers), Université de Rouen Normandie
[Portfolio](https://claude.ai/artifact/PwP38zRMHcdxKxF3cNR9Vn)
