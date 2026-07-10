-- ====================================================================================
-- CASO DE ESTUDO: Otimização de Query sob Restrição de Escrita em Produção
-- Problema Original: Query demorava mais de 10 minutos (Timeout).
-- Restrição: Proibido criar índices nas tabelas do ERP/Backend para evitar conflitos.
-- Solução: Extração para TempDB, Indexação Local e Resolução de Clausura NOT EXISTS.
-- Resultado: Tempo reduzido para menos de 1 minuto (Melhoria de >90%).
-- Autor: Emival Miguel
-- ====================================================================================

-- PASSO 1: Isolamento do subconjunto de dados crítico em Tabela Temporária
DROP TABLE IF EXISTS #cte_guias_emolumento;

SELECT
    GG.ID,
    GG.codigo_guia_pagamento,
    E.emolumento,
    GG.codigo_aluno
INTO #cte_guias_emolumento
FROM t_guia_pagamento_historico GG
LEFT JOIN t_emolumento E ON GG.codigo_emolumento = E.ID
WHERE E.ID IN (101, 102, 103, 104); -- IDs mascarados para preservação de regras de negócio

-- PASSO 2: Criação de Índice Local na Tabela Temporária (Garante busca em O(log n))
CREATE INDEX IX_temp_guias_emolumento_guia 
    ON #cte_guias_emolumento (codigo_guia_pagamento, codigo_aluno);

-- PASSO 3: Consulta Principal Otimizada com junções baseadas no novo índice
SELECT DISTINCT
    A.NOME,
    A.numero_de_aluno,
    G.numero_guia,
    G.data_emissao, 
    ISNULL(CAST(G.data_liquidacao AS VARCHAR(255)), 'N/A') AS data_liquidacao,
    GE.emolumento,
    CASE
        -- Validação de existência extremamente veloz usando o índice da tabela temporária
        WHEN NOT EXISTS (
            SELECT 1
            FROM #cte_guias_emolumento X
            WHERE X.codigo_aluno = A.ID
              AND X.codigo_guia_pagamento = G.ID
        ) THEN 'N/Emitida'
        WHEN G.liquidada = 1 AND G.anulada = 0 THEN 'Liquidada'
        WHEN G.anulada = 1 THEN 'Anulada'
        ELSE 'N/Liquidada' 
    END AS situacao_guia
FROM T_ALUNO A
LEFT JOIN #cte_guias_emolumento GE ON GE.codigo_aluno = A.ID
LEFT JOIN t_guia_pagamento G ON GE.codigo_guia_pagamento = G.ID
WHERE G.data_emissao >= '20260119';
