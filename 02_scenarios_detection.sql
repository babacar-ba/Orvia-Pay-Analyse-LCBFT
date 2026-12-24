-- SC06 : opérations avec un pays sous sanctions
DELETE FROM alertes WHERE code_scenario = 'SC06';

INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT cl.id_client,
       t.id_transaction,
       'SC06',
       CAST(t.date_heure AS DATE),
       50,
       'Ouverte',
       CONCAT('Opération avec ', p.nom_pays, ' (pays sous sanctions)')
FROM transactions t
INNER JOIN pays p
    ON t.pays_contrepartie = p.code_pays
INNER JOIN comptes co
    ON t.id_compte = co.id_compte
INNER JOIN clients cl
    ON co.id_client = cl.id_client
WHERE p.sous_sanctions = 1;

SELECT * FROM alertes ORDER BY code_scenario, id_client;

-- SC04 : incohérence entre revenus et activité
DELETE FROM alertes WHERE code_scenario = 'SC04';             -- ← le code du scénario

WITH credits_client AS (
    SELECT co.id_client,
           SUM(t.montant) AS total_credits
    FROM transactions t
    INNER JOIN comptes co
        ON t.id_compte = co.id_compte
    WHERE t.sens = 'Crédit'
    GROUP BY co.id_client
)
INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT cl.id_client,
       NULL,
       'SC04',
       '2026-06-30',
       30,
       'Ouverte',
       CONCAT('Crédits annuels : ', cc.total_credits, ' € pour un revenu déclaré de ', cl.revenu_annuel_declare, ' €')
FROM credits_client cc
INNER JOIN clients cl
    ON cc.id_client = cl.id_client                           -- ← la colonne commune
WHERE cc.total_credits >= 3 * cl.revenu_annuel_declare       -- ← 3 fois le revenu
  AND cc.total_credits >= 20000;                             -- ← le seuil minimum

SELECT * FROM alertes ORDER BY code_scenario, id_client;
------------------------------------------------------------
-- SC03 : hausse brutale de l'activité (niveau 5, LAG)
------------------------------------------------------------
DELETE FROM alertes WHERE code_scenario = 'SC03';

WITH mensuel AS (
    SELECT id_compte,
           DATEFROMPARTS(YEAR(date_heure), MONTH(date_heure), 1) AS mois,
           SUM(montant) AS total_credits
    FROM transactions
    WHERE sens = 'Crédit'
    GROUP BY id_compte, DATEFROMPARTS(YEAR(date_heure), MONTH(date_heure), 1)
),
avec_mois_precedent AS (
    SELECT id_compte, mois, total_credits,
           LAG(total_credits) OVER (PARTITION BY id_compte ORDER BY mois) AS credits_mois_precedent
    FROM mensuel
),
hausses AS (
    SELECT id_compte, mois
    FROM avec_mois_precedent
    WHERE total_credits >= 5 * credits_mois_precedent
      AND total_credits >= 10000
)
INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT co.id_client, NULL, 'SC03', MIN(h.mois), 20, 'Ouverte',
       CONCAT(COUNT(*), ' mois avec des crédits au moins 5 fois supérieurs au mois précédent')
FROM hausses h
INNER JOIN comptes co ON h.id_compte = co.id_compte
GROUP BY co.id_client;

------------------------------------------------------------
-- SC05 : compte de passage (crédit renvoyé à l'étranger sous 3 jours)
------------------------------------------------------------
DELETE FROM alertes WHERE code_scenario = 'SC05';

INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT co.id_client, NULL, 'SC05', CAST(MIN(c.date_heure) AS DATE), 40, 'Ouverte',
       CONCAT(COUNT(DISTINCT c.id_transaction), ' crédit(s) >= 10 000 € renvoyé(s) à l''international sous 3 jours')
FROM transactions c
INNER JOIN transactions d
    ON  d.id_compte = c.id_compte
    AND d.sens = 'Débit'
    AND d.type_operation = 'Virement international'
    AND d.date_heure >= c.date_heure
    AND d.date_heure <= DATEADD(day, 3, c.date_heure)
    AND d.montant BETWEEN 0.85 * c.montant AND c.montant
INNER JOIN comptes co ON c.id_compte = co.id_compte
WHERE c.sens = 'Crédit'
  AND c.montant >= 10000
GROUP BY co.id_client;

------------------------------------------------------------
-- SC07 : opérations avec des pays à risque élevé (hors sanctions)
------------------------------------------------------------
DELETE FROM alertes WHERE code_scenario = 'SC07';

INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT co.id_client, NULL, 'SC07', CAST(MIN(t.date_heure) AS DATE), 20, 'Ouverte',
       CONCAT(COUNT(*), ' opération(s) avec des pays à risque élevé, total ', SUM(t.montant), ' €')
FROM transactions t
INNER JOIN pays p ON t.pays_contrepartie = p.code_pays
INNER JOIN comptes co ON t.id_compte = co.id_compte
WHERE (p.risque_pays = 'Élevé' OR p.liste_surveillance = 1)
  AND p.sous_sanctions = 0
  AND t.montant >= 1000
GROUP BY co.id_client;

------------------------------------------------------------
-- SC08 : KYC non conforme + activité significative au T2 2026
------------------------------------------------------------
DELETE FROM alertes WHERE code_scenario = 'SC08';

WITH derniere_revue AS (
    SELECT id_client, statut_kyc, date_prochaine_revue,
           ROW_NUMBER() OVER (PARTITION BY id_client ORDER BY date_revue DESC, id_kyc DESC) AS rang
    FROM kyc
),
credits_t2 AS (
    SELECT co.id_client, SUM(t.montant) AS credits_trimestre
    FROM transactions t
    INNER JOIN comptes co ON t.id_compte = co.id_compte
    WHERE t.sens = 'Crédit'
      AND t.date_heure >= '2026-04-01'
      AND t.date_heure <  '2026-07-01'
    GROUP BY co.id_client
)
INSERT INTO alertes (id_client, id_transaction, code_scenario, date_alerte, score, statut_alerte, commentaire_analyste)
SELECT cl.id_client, NULL, 'SC08', '2026-06-30', 20, 'Ouverte',
       CONCAT('KYC non conforme (', COALESCE(dr.statut_kyc, 'aucun KYC'),
              CASE WHEN dr.date_prochaine_revue < '2026-06-30' THEN ', revue échue' ELSE '' END,
              ') avec ', ct.credits_trimestre, ' € de crédits au T2 2026')
FROM clients cl
LEFT JOIN derniere_revue dr ON cl.id_client = dr.id_client AND dr.rang = 1
INNER JOIN credits_t2 ct ON cl.id_client = ct.id_client
WHERE (dr.id_client IS NULL
       OR dr.statut_kyc IN ('Incomplet', 'Expiré')
       OR dr.date_prochaine_revue < '2026-06-30')
  AND ct.credits_trimestre >= 10000;

------------------------------------------------------------
-- Contrôle : nombre d'alertes par scénario
------------------------------------------------------------
SELECT code_scenario, COUNT(*) AS nb_alertes
FROM alertes
GROUP BY code_scenario
ORDER BY code_scenario;

SELECT TOP 20
       id_client,
       SUM(score)                    AS score_total,
       COUNT(*)                      AS nb_alertes,
       COUNT(DISTINCT code_scenario) AS nb_scenarios
FROM alertes
GROUP BY id_client
ORDER BY score_total DESC;

SELECT TOP 20
       a.id_client,
       COALESCE(cl.raison_sociale, CONCAT(cl.nom, ' ', cl.prenom)) AS client,
       cl.type_client,
       cl.niveau_risque,
       SUM(a.score)                    AS score_total,
       COUNT(*)                        AS nb_alertes,
       COUNT(DISTINCT a.code_scenario) AS nb_scenarios,
       CASE
           WHEN SUM(a.score) >= 100 THEN 'Priorité 1'     -- ← seuil Priorité 1
           WHEN SUM(a.score) >= 50  THEN 'Priorité 2'     -- ← seuil Priorité 2
           ELSE 'Priorité 3'
       END AS priorite
FROM alertes a
INNER JOIN clients cl
    ON a.id_client = cl.id_client                         -- ← la colonne commune
GROUP BY a.id_client, cl.raison_sociale, cl.nom, cl.prenom, cl.type_client, cl.niveau_risque
ORDER BY score_total DESC, nb_scenarios DESC;
