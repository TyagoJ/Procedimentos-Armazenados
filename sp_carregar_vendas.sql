CREATE OR ALTER PROCEDURE carregarVendas
    @DataInicio DATE = NULL,
    @DataFim DATE = NULL
AS
BEGIN
    SET NOCOUNT ON;

    -- Variáveis de contagem
    DECLARE @TotalProcessado INT = 0,
            @TotalInserido INT = 0,
            @TotalAtualizado INT = 0;

    -- Limpar staging temporária
    IF OBJECT_ID('tempdb..#Triagem') IS NOT NULL
        DROP TABLE #Triagem;

    -- Seleciona apenas registros válidos
    SELECT 
           TRIM(produto_nome)   AS produto_nome, 
           TRIM(vendedor_nome)  AS vendedor_nome,
           TRIM(cliente_nome)   AS cliente_nome,
           valor_unitario,
           quantidade,
           data_venda
    INTO #Triagem
    FROM StagingVendas
    WHERE produto_nome   IS NOT NULL
      AND vendedor_nome  IS NOT NULL
      AND cliente_nome   IS NOT NULL
      AND valor_unitario > 0
      AND quantidade > 0
      AND data_venda IS NOT NULL
      AND (data_venda >= ISNULL(@DataInicio, data_venda))
      AND (data_venda <= ISNULL(@DataFim, data_venda));

    -- Contagem total processada
    SELECT @TotalProcessado = COUNT(*) FROM #Triagem;

    -- Criar tabela para registrar ações do MERGE
    IF OBJECT_ID('tempdb..#Acao') IS NOT NULL
        DROP TABLE #Acao;

    CREATE TABLE #Acao (Acao NVARCHAR(10));

    -- MERGE na tabela de destino
    MERGE Vendas AS destino
    USING (
        SELECT 
            t.produto_nome,
            t.cliente_nome,
            t.vendedor_nome,
            t.data_venda,
            t.quantidade,
            t.valor_unitario,
            p.id_produto,
            c.id_cliente,
            v.id_vendedor
        FROM #Triagem t
        JOIN Produtos p   ON p.nome = t.produto_nome
        JOIN Clientes c   ON c.nome = t.cliente_nome
        JOIN Vendedores v ON v.nome = t.vendedor_nome
    ) AS origem
    ON destino.id_produto  = origem.id_produto
   AND destino.id_cliente  = origem.id_cliente
   AND destino.id_vendedor = origem.id_vendedor
   AND destino.data_venda  = origem.data_venda

    -- Atualizar se quantidade ou valor mudaram
    WHEN MATCHED AND (
        destino.quantidade <> origem.quantidade
        OR destino.valor_unitario <> origem.valor_unitario
    ) THEN 
        UPDATE SET
            destino.quantidade = origem.quantidade,
            destino.valor_unitario = origem.valor_unitario

    -- Inserir novos registros
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (id_produto, id_cliente, id_vendedor, quantidade, valor_unitario, data_venda)
        VALUES (origem.id_produto, origem.id_cliente, origem.id_vendedor, origem.quantidade, origem.valor_unitario, origem.data_venda)

    -- Captura ação
    OUTPUT $action INTO #Acao;

    -- Contagem de inserções e atualizações
    SELECT @TotalInserido   = COUNT(*) FROM #Acao WHERE Acao = 'INSERT';
    SELECT @TotalAtualizado = COUNT(*) FROM #Acao WHERE Acao = 'UPDATE';

    -- Mensagem de resultado
    PRINT '=== RESULTADOS DA CARGA ===';
    PRINT 'Registros válidos processados: ' + CAST(@TotalProcessado AS VARCHAR);
    PRINT 'Inseridos: '   + CAST(@TotalInserido AS VARCHAR);
    PRINT 'Atualizados: ' + CAST(@TotalAtualizado AS VARCHAR);
END;
GO