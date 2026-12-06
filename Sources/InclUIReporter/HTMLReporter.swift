import Foundation
import InclUICore

/// A self-contained report that remains readable offline and without JavaScript.
public struct HTMLReporter: AnalysisReporter {
    public init() {}

    public func render(_ result: AnalysisResult) -> String {
        let diagnostics = HumanReportSupport.orderedDiagnostics(result)
        let affectedFiles = Set(diagnostics.map(\.filePath)).count
        let issues = result.analysisIssues ?? []
        let rules = Dictionary(grouping: diagnostics, by: \.ruleIdentifier)
        let ruleOptions = rules.keys.sorted().map { identifier in
            let title = rules[identifier]?.first.map { RuleGuidance.forDiagnostic($0).title } ?? identifier
            return "<option value=\"\(escape(identifier))\">\(escape(identifier)) · \(escape(title))</option>"
        }.joined(separator: "\n")
        let fileOptions = Set(diagnostics.map(\.filePath)).sorted().map { path in
            "<option value=\"\(escape(path))\">\(escape(HumanReportSupport.displayPath(path, in: result)))</option>"
        }.joined(separator: "\n")
        let date = ISO8601DateFormatter().string(from: result.generatedAt)
        let analysisTime = result.timing.map {
            "<p class=\"timestamp\">\(escape(HumanReportSupport.analysisTime($0)))</p>"
        } ?? ""
        let summaryTitle: String
        let summaryText: String
        if !issues.isEmpty {
            summaryTitle = "Análise incompleta"
            summaryText = "\(result.analyzedFiles.count) arquivos foram analisados, mas houve problemas de acesso. Revise as ocorrências disponíveis e resolva os problemas de leitura antes de considerar a cobertura desta execução."
        } else if result.analyzedFiles.isEmpty {
            summaryTitle = "Nenhum arquivo foi analisado"
            summaryText = "Confira os caminhos de entrada e as mensagens da execução. É preciso analisar arquivos Swift para gerar uma revisão."
        } else if diagnostics.isEmpty {
            summaryTitle = "Nenhuma ocorrência nas regras verificadas"
            summaryText = "O código analisado não acionou as regras desta ferramenta. Continue com a validação manual para revisar a experiência real no app."
        } else {
            summaryTitle = "\(diagnostics.count) \(diagnostics.count == 1 ? "ponto para revisar" : "pontos para revisar")"
            summaryText = "Em \(affectedFiles) \(affectedFiles == 1 ? "arquivo" : "arquivos"). Comece pela prioridade alta; cada ocorrência mostra onde revisar, por que isso importa e como ajustar."
        }
        let issueNotice = issues.isEmpty ? "" : """
        <section class="coverage-alert" aria-labelledby="coverage-title">
          <h2 id="coverage-title">Atenção à cobertura: análise incompleta</h2>
          <p>\(issues.count) \(issues.count == 1 ? "problema impediu" : "problemas impediram") a análise completa. Corrija os caminhos ou as permissões e execute novamente.</p>
          <ul>\(issues.map { "<li><code>\(escape($0.filePath))</code><br>\(escape($0.message))</li>" }.joined())</ul>
        </section>
        """
        let findingContent = diagnostics.isEmpty ? """
        <div class="empty-state">
          <span class="eyebrow">\(result.analyzedFiles.isEmpty || !issues.isEmpty ? "Cobertura pendente" : "Próxima etapa")</span>
          <h3>\(escape(summaryTitle))</h3>
          <p>\(escape(summaryText))</p>
          <a href="#manual">Ir para a validação manual <span aria-hidden="true">↗</span></a>
        </div>
        """ : renderFindingGroups(diagnostics, result: result)
        let checklist = HumanReportSupport.manualChecks.enumerated().map { index, check in
            "<li><label><input type=\"checkbox\" id=\"manual-\(index)\"><span>\(escape(check))</span></label></li>"
        }.joined(separator: "\n")
        let analyzedFiles = result.analyzedFiles.map {
            "<li><code>\(escape($0))</code></li>"
        }.joined(separator: "\n")
        let inputPaths = result.inputPaths.map { "<li><code>\(escape($0))</code></li>" }.joined()

        return """
        <!doctype html>
        <html lang="pt-BR">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <meta name="color-scheme" content="light dark">
          <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
          <title>Revisão de acessibilidade · InclUI</title>
          <style>\(Self.styles)</style>
        </head>
        <body>
          <a class="skip-link" href="#main">Ir para o relatório</a>
          <header class="masthead wrap">
            <div class="brand"><span class="brand-mark" aria-hidden="true"></span><span>InclUI<span class="brand-subtitle">Relatório para desenvolvimento</span></span></div>
            <div class="header-actions"><nav aria-label="Seções do relatório"><a href="#findings">Ocorrências</a><a href="#manual">Validação manual</a><a href="#scope">Escopo</a></nav><div class="theme-control interactive" hidden><label for="theme">Aparência</label><select id="theme" aria-label="Aparência do relatório"><option value="system">Sistema</option><option value="light">Claro</option><option value="dark">Escuro</option></select></div></div>
          </header>
          <main id="main" class="wrap">
            <section class="hero" aria-labelledby="report-title">
              <div><p class="eyebrow">Código mais acessível, ajuste por ajuste</p><h1 id="report-title">Revisão de<br>acessibilidade<span class="accent">.</span></h1><p class="hero-description">Encontre o ponto no código, entenda o impacto para quem usa o app e revise a correção sugerida.</p></div>
              <div class="summary-panel"><span class="eyebrow">Nesta execução</span><h2>\(escape(summaryTitle))</h2><p>\(escape(summaryText))</p><p class="timestamp">Gerado em <time datetime="\(escape(date))">\(escape(date.replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: " UTC")))</time></p>\(analysisTime)</div>
            </section>
            <div class="stats" aria-label="Resumo da análise">
              \(stat(result.summary.bySeverity["high", default: 0], label: "Prioridade alta", detail: "Revise primeiro", severity: "high"))
              \(stat(result.summary.bySeverity["medium", default: 0], label: "Prioridade média", detail: "Planeje os ajustes", severity: "medium"))
              \(stat(result.summary.bySeverity["low", default: 0], label: "Prioridade baixa", detail: "Confira o contexto", severity: "low"))
              \(stat(result.analyzedFiles.count, label: "Arquivos analisados", detail: "\(affectedFiles) com ocorrências", severity: "files"))
            </div>
            \(issueNotice)
            <p class="scope-note"><strong>Como interpretar.</strong> \(escape(HumanReportSupport.scopeNote)) Prioridade indica a ordem sugerida de revisão; confirme cada ocorrência no contexto da interface.</p>
            <section id="findings" aria-labelledby="findings-title">
              <div class="section-heading"><div><p class="eyebrow">01 / Revisar o código</p><h2 id="findings-title">Ocorrências <span class="count">\(diagnostics.count)</span></h2></div><button class="button secondary interactive" id="print-report" type="button" hidden>Imprimir / salvar PDF</button></div>
              <div class="filters interactive" hidden>
                <div class="search-field"><label for="search">Buscar no relatório</label><input id="search" type="search" placeholder="Arquivo, regra, código ou orientação…" autocomplete="off"></div>
                <div><label for="severity-filter">Prioridade</label><select id="severity-filter"><option value="">Todas</option><option value="high">Alta</option><option value="medium">Média</option><option value="low">Baixa</option></select></div>
                <div><label for="rule-filter">Regra</label><select id="rule-filter"><option value="">Todas as regras</option>\(ruleOptions)</select></div>
                <div><label for="file-filter">Arquivo</label><select id="file-filter"><option value="">Todos os arquivos</option>\(fileOptions)</select></div>
                <button class="button secondary" type="button" id="clear-filters">Limpar filtros</button>
              </div>
              <p id="result-count" class="result-count interactive" role="status" hidden>\(diagnostics.count) de \(diagnostics.count) ocorrências</p>
              <noscript><p class="scope-note">Abra um tema e uma regra para consultar as ocorrências.</p></noscript>
              <div class="findings-list">\(findingContent)</div>
              <div id="no-matches" class="empty-state" hidden><h3>Nenhuma ocorrência corresponde aos filtros</h3><p>Tente outro termo ou limpe os filtros para voltar à lista completa.</p><button class="button" type="button" id="reset-empty">Mostrar todas as ocorrências</button></div>
            </section>
            <section id="manual" class="manual-section" aria-labelledby="manual-title">
              <div class="section-heading"><div><p class="eyebrow">02 / Validar no app</p><h2 id="manual-title">O código é parte da revisão.</h2></div></div>
              <p class="section-intro">Depois dos ajustes, rode a ferramenta novamente e teste os principais fluxos no dispositivo ou simulador. Esta lista ajuda a revisar o que a análise estática não confirma.</p>
              <ul class="checklist">\(checklist)</ul>
              <p class="small-note">As marcações servem para esta sessão e não são salvas no arquivo. Registre os resultados no processo de revisão do time.</p>
            </section>
            <section id="scope" class="scope-section" aria-labelledby="scope-title">
              <div class="section-heading"><div><p class="eyebrow">03 / Conferir a cobertura</p><h2 id="scope-title">Escopo desta execução</h2></div></div>
              <div class="scope-grid"><div><h3>Entradas solicitadas</h3><ul class="path-list">\(inputPaths.isEmpty ? "<li>Nenhum caminho informado.</li>" : inputPaths)</ul></div><div><h3>Sobre este relatório</h3><p>\(result.analyzedFiles.count) \(result.analyzedFiles.count == 1 ? "arquivo analisado" : "arquivos analisados") · \(affectedFiles) \(affectedFiles == 1 ? "arquivo com ocorrências" : "arquivos com ocorrências").</p><p>As localizações apontam para o código no momento da análise; execute novamente após editar. Os exemplos são ilustrativos e precisam ser adaptados ao comportamento da sua interface.</p></div></div>
              <details class="file-inventory"><summary>Ver lista de arquivos analisados (\(result.analyzedFiles.count))</summary><ul class="path-list">\(analyzedFiles.isEmpty ? "<li>Nenhum arquivo analisado.</li>" : analyzedFiles)</ul></details>
            </section>
          </main>
          <footer class="wrap footer"><span>InclUI</span><span>Análise estática · revisão humana · teste no app</span></footer>
          <div id="copy-feedback" class="copy-feedback" role="status" aria-live="polite"></div>
          <dialog id="copy-dialog" aria-labelledby="copy-title"><h2 id="copy-title">Copie o texto selecionado</h2><p>Seu navegador não permitiu a cópia automática. Use ⌘C no macOS ou Ctrl+C no Windows/Linux.</p><label class="sr-only" for="copy-text">Texto para copiar</label><textarea id="copy-text" readonly rows="12"></textarea><button class="button" id="close-copy" type="button">Fechar</button></dialog>
          <script>\(Self.script)</script>
        </body>
        </html>
        """
    }

    private enum FindingCategory: String, CaseIterable {
        case namesAndImages
        case textTouchAndColor
        case controlsGesturesAndMotion
        case other

        init(rule: String) {
            switch rule {
            case "SAC001", "SAC002", "SAC006": self = .namesAndImages
            case "SAC003", "SAC004", "SAC005", "SAC009": self = .textTouchAndColor
            case "SAC007", "SAC008", "SAC010", "SAC011": self = .controlsGesturesAndMotion
            default: self = .other
            }
        }

        var title: String {
            switch self {
            case .namesAndImages: "Nomes e imagens"
            case .textTouchAndColor: "Texto, toque e cor"
            case .controlsGesturesAndMotion: "Controles, gestos e movimento"
            case .other: "Outras regras"
            }
        }

        var description: String {
            switch self {
            case .namesAndImages: "Rótulos, imagens e metadados acessíveis."
            case .textTouchAndColor: "Dynamic Type, tamanho dos controles e uso da cor."
            case .controlsGesturesAndMotion: "Ocultação, gestos de toque e arrasto, animações repetitivas."
            case .other: ""
            }
        }
    }

    private func renderFindingGroups(_ diagnostics: [Diagnostic], result: AnalysisResult) -> String {
        // Keep the priority-ordered occurrence numbers used by existing permalinks.
        let categories = Dictionary(grouping: diagnostics.enumerated()) {
            FindingCategory(rule: $0.element.ruleIdentifier)
        }
        return FindingCategory.allCases.compactMap { category in
            guard let findings = categories[category] else { return nil }
            let rules = Dictionary(grouping: findings, by: { $0.element.ruleIdentifier })
            let orderedRules = rules.values.sorted { left, right in
                let first = left[0].element
                let second = right[0].element
                return (HumanReportSupport.priorityRank(first.severity), first.ruleIdentifier)
                    < (HumanReportSupport.priorityRank(second.severity), second.ruleIdentifier)
            }
            let ruleGroups = orderedRules.map { ruleFindings in
                let diagnostic = ruleFindings[0].element
                let title = RuleGuidance.forDiagnostic(diagnostic).title
                let priority = HumanReportSupport.severityLabel(diagnostic.severity).lowercased()
                let priorityLabel = ruleFindings.allSatisfy { $0.element.severity == diagnostic.severity }
                    ? "Prioridade" : "Maior prioridade"
                let cards = ruleFindings.map { index, finding in
                    renderDiagnostic(finding, index: index + 1, result: result)
                }.joined(separator: "\n")
                return """
                <details class="finding-rule">
                  <summary><span class="group-label"><span class="rule-id">\(escape(diagnostic.ruleIdentifier))</span><strong>\(escape(title))</strong><span class="badge \(diagnostic.severity.rawValue)">\(priorityLabel) \(priority)</span></span>\(findingCount(ruleFindings.count))</summary>
                  <div class="rule-findings">\(cards)</div>
                </details>
                """
            }.joined(separator: "\n")
            let description = category.description.isEmpty ? "" : "<span class=\"category-description\">\(category.description)</span>"
            return """
            <details class="finding-category" data-category="\(category.rawValue)">
              <summary><span class="group-label"><strong>\(category.title)</strong>\(description)</span>\(findingCount(findings.count))</summary>
              <div class="category-rules">\(ruleGroups)</div>
            </details>
            """
        }.joined(separator: "\n")
    }

    private func findingCount(_ total: Int) -> String {
        "<span class=\"group-count\"><span class=\"filtered-count\" hidden></span>\(total) \(total == 1 ? "ocorrência" : "ocorrências")</span>"
    }

    private func renderDiagnostic(_ diagnostic: Diagnostic, index: Int, result: AnalysisResult) -> String {
        let guidance = RuleGuidance.forDiagnostic(diagnostic)
        let path = HumanReportSupport.displayPath(diagnostic.filePath, in: result)
        let location = "\(diagnostic.filePath):\(diagnostic.line):\(diagnostic.column)"
        let priority = HumanReportSupport.severityLabel(diagnostic.severity)
        let references = diagnostic.references.map { reference in
            let label = "\(reference.source) · \(reference.criterion)"
            guard let url = safeReferenceURL(reference.url) else { return "<li>\(escape(label))</li>" }
            return "<li><a href=\"\(escape(url))\" rel=\"noreferrer\">\(escape(label)) <span aria-hidden=\"true\">↗</span></a></li>"
        }.joined(separator: "\n")
        let source: String
        let sourceText: String
        if let context = diagnostic.sourceContext, !context.isEmpty {
            let width = String(context.map(\.line).max() ?? diagnostic.line).count
            let lines = context.map { entry in
                let number = String(repeating: " ", count: max(0, width - String(entry.line).count)) + String(entry.line)
                let current = entry.line == diagnostic.line
                let text = "\(current ? "›" : " ") \(number) │ \(entry.text)"
                return "<span class=\"source-line\(current ? " source-current" : "")\">\(escape(text))</span>"
            }.joined(separator: "\n")
            source = "<div class=\"source-block\"><p class=\"code-label\">Contexto do código · › marca a linha \(diagnostic.line)</p><pre><code>\(lines)</code></pre></div>"
            sourceText = context.map { "\($0.line == diagnostic.line ? ">" : " ") \($0.line) | \($0.text)" }.joined(separator: "\n")
        } else if let excerpt = diagnostic.sourceExcerpt {
            source = "<div class=\"source-block\"><p class=\"code-label\">Trecho encontrado · linha \(diagnostic.line)</p><pre><code>\(escape(excerpt))</code></pre></div>"
            sourceText = excerpt
        } else {
            source = "<p class=\"small-note\">Trecho indisponível. Abra o arquivo na linha indicada para revisar o contexto.</p>"
            sourceText = "Não disponível; consulte o arquivo na localização indicada."
        }
        let ticket = """
        [\(diagnostic.ruleIdentifier)] \(guidance.title)
        Prioridade: \(priority)
        Localização: \(location)

        O que revisar: \(guidance.problem)
        Impacto: \(guidance.impact)
        Como ajustar: \(guidance.fix)
        Como validar: \(guidance.verification)
        Atenção ao contexto: \(guidance.caveat)

        Trecho encontrado:
        \(sourceText)

        Encontrado por InclUI. Confirme a ocorrência na interface; a análise estática não certifica conformidade.
        """
        let examples = guidance.before.isEmpty || guidance.after.isEmpty ? "" : """
        <div class="example-heading"><h4>Exemplo de ajuste</h4><span>Ilustrativo · adapte ao seu código</span></div>
        <div class="examples"><div><p class="code-label">Antes</p><pre><code>\(escape(guidance.before))</code></pre></div><div class="after"><p class="code-label">Depois</p><pre><code>\(escape(guidance.after))</code></pre></div></div>
        """
        return """
        <article id="finding-\(index)" class="finding" data-severity="\(diagnostic.severity.rawValue)" data-rule="\(escape(diagnostic.ruleIdentifier))" data-file="\(escape(diagnostic.filePath))" aria-labelledby="finding-title-\(index)">
          <div class="finding-top"><div class="finding-tags"><span class="badge \(diagnostic.severity.rawValue)">Prioridade \(escape(priority.lowercased()))</span><span class="rule-id">\(escape(diagnostic.ruleIdentifier))</span><span class="finding-number">#\(index)</span></div><a class="permalink" href="#finding-\(index)" aria-label="Link para a ocorrência \(index)">#</a></div>
          <h3 id="finding-title-\(index)">\(escape(guidance.title))</h3>
          <p class="finding-problem">\(escape(guidance.problem))</p>
          <div class="location"><span class="eyebrow">Onde revisar</span><p><code title="\(escape(diagnostic.filePath))">\(escape(path))</code><span class="line-number">linha \(diagnostic.line), coluna \(diagnostic.column)</span></p><p class="full-location"><code>\(escape(location))</code></p><button class="text-button interactive copy-location" type="button" hidden>Copiar localização<span class="sr-only"> da ocorrência \(index)</span></button></div>
          \(source)
          <div class="guidance-grid"><section><h4>Por que ajustar</h4><p>\(escape(guidance.impact))</p></section><section><h4>Como ajustar</h4><p>\(escape(guidance.fix))</p></section></div>
          \(examples)
          <div class="verification"><h4>Como confirmar no app</h4><p>\(escape(guidance.verification))</p></div>
          <p class="context-note"><strong>Considere o contexto.</strong> \(escape(guidance.caveat))</p>
          <details class="references"><summary>Detalhes da regra e referências</summary><p><strong>Mensagem do analisador:</strong> \(escape(diagnostic.description))</p>\(references.isEmpty ? "<p>Esta regra não informou referências.</p>" : "<ul>\(references)</ul>")</details>
          <div class="finding-actions interactive" hidden><button class="button secondary copy-ticket" type="button">Copiar para uma tarefa<span class="sr-only">: ocorrência \(index)</span></button><span>Inclui localização, impacto, ajuste e validação.</span></div>
          <pre class="ticket-source" hidden>\(escape(ticket))</pre>
        </article>
        """
    }

    private func stat(_ count: Int, label: String, detail: String, severity: String) -> String {
        "<div class=\"stat \(severity)\"><span class=\"stat-label\">\(label)</span><strong>\(count)</strong><span class=\"stat-detail\">\(detail)</span></div>"
    }

    private func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    /// Only ordinary web references can become links; source paths are copied as text.
    private func safeReferenceURL(_ value: String) -> String? {
        guard !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }),
              let url = URLComponents(string: value),
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url.url?.absoluteString
    }

    private static let styles = #"""
    :root{color-scheme:light;--ink:#202124;--muted:#555b62;--paper:#f7f7f6;--white:#fff;--line:#d8dadd;--brand:#b54814;--brand-hover:#92340b;--brand-soft:#fff0e8;--button-ink:#fff;--high:#a5233e;--high-bg:#fcebf0;--medium:#805000;--medium-bg:#fff3d7;--low:#235b87;--low-bg:#eaf3fa;--subtle:#f1f2f2;--code:#fafafa;--after:#eef5ef;--after-line:#bad5c1;--after-ink:#28643a;--focus:#275fbb;--radius:14px;--mono:ui-monospace,SFMono-Regular,Consolas,"Liberation Mono",monospace}
    
    *{box-sizing:border-box}
    html{scroll-behavior:smooth;scroll-padding-top:24px}
    body{margin:0;background:var(--paper);color:var(--ink);font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif;font-size:16px;line-height:1.65}
    a{color:var(--brand);text-underline-offset:4px}
    button,input,select,textarea{font:inherit}
    button,a,input,select,summary{touch-action:manipulation}
    button{cursor:pointer}
    a:focus-visible,button:focus-visible,input:focus-visible,select:focus-visible,textarea:focus-visible,summary:focus-visible{outline:3px solid var(--focus);outline-offset:4px}
    h1,h2,h3,h4,p{margin-top:0}
    h1,h2,h3,h4{line-height:1.2}
    h2{font-size:28px;letter-spacing:-.6px;margin-bottom:12px}
    h3{font-size:23px;letter-spacing:-.35px}
    h4{font-size:16px;margin-bottom:9px}
    p{margin-bottom:14px}
    pre,code{font-family:var(--mono)}
    code{font-size:.88em}
    pre{margin:0;white-space:pre;overflow:auto;max-width:100%;tab-size:4}
    pre code{font-size:13px;line-height:1.75}
    button[hidden],[hidden]{display:none!important}
    .wrap{width:min(1184px,calc(100% - 80px));margin-inline:auto}
    .masthead{display:flex;align-items:center;justify-content:space-between;gap:24px;padding-block:30px;border-bottom:1px solid var(--line)}
    .brand{display:flex;align-items:center;gap:13px;font-weight:700;font-size:14px;line-height:1.4}
    .brand-mark{display:block;flex:none;width:32px;height:32px;background:url("\#(ReportBrandIcon.dataURI)") center / contain no-repeat}
    .brand-subtitle{display:block;font-size:12px;font-weight:400;color:var(--muted);margin-top:3px}
    .header-actions{display:flex;align-items:center;gap:26px;flex-wrap:wrap}.theme-control{display:flex;align-items:center;gap:7px;font-size:12px;color:var(--muted)}.theme-control select{background:var(--white);border:1px solid var(--line);border-radius:7px;color:var(--ink);padding:6px 8px;max-width:110px}.masthead nav{display:flex;gap:26px;font-size:13px;font-weight:600}
    .masthead nav a{text-decoration:none}
    .hero{display:grid;grid-template-columns:1.25fr 1fr;gap:72px;padding-block:54px 38px;align-items:center}
    .eyebrow{text-transform:uppercase;letter-spacing:1.55px;font-size:11px;font-weight:750;color:var(--muted);margin-bottom:18px}
    .hero h1{font-size:clamp(36px,4vw,52px);font-weight:750;letter-spacing:-2.7px;line-height:1.03;margin-bottom:24px}
    .accent{color:var(--brand)}
    .hero-description{max-width:490px;color:var(--muted);font-size:16px;margin-bottom:0}
    .summary-panel{border-left:3px solid var(--brand);padding:5px 0 5px 26px}
    .summary-panel .eyebrow{display:block;margin-bottom:14px}
    .summary-panel h2{font-size:30px;max-width:400px}
    .summary-panel>p{color:var(--muted);font-size:14px}
    .summary-panel .timestamp{font-family:var(--mono);font-size:10px;margin:24px 0 0;color:var(--muted)}
    .stats{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}
    .stat{background:var(--white);padding:19px 22px;border:1px solid var(--line);border-radius:12px;position:relative}
    .stat:before{content:"";position:absolute;top:22px;right:21px;width:8px;height:8px;border-radius:50%;background:var(--brand)}
    .stat.high:before{background:var(--high)}
    .stat.medium:before{background:var(--medium)}
    .stat.low:before{background:var(--low)}
    .stat-label,.stat-detail{display:block;font-size:12px;color:var(--muted)}
    .stat-label{font-weight:650;padding-right:16px}
    .stat strong{display:block;font-size:39px;line-height:1.5;letter-spacing:-1.5px;font-weight:650}
    .scope-note{font-size:13px;color:var(--muted);margin:22px 0 50px;max-width:1060px}
    .scope-note strong{color:var(--ink)}
    .coverage-alert{border:1px solid var(--medium);border-left:5px solid var(--high);background:var(--high-bg);border-radius:12px;padding:23px;margin-top:24px}
    .coverage-alert h2{font-size:20px}
    .coverage-alert li{overflow-wrap:anywhere;margin-bottom:12px}
    .section-heading{display:flex;align-items:center;justify-content:space-between;gap:20px;margin-bottom:22px}
    .section-heading .eyebrow{margin-bottom:10px}
    .section-heading h2{margin-bottom:0}
    .count{display:inline-block;vertical-align:middle;border:1px solid var(--line);border-radius:100px;min-width:34px;padding:5px 9px;margin-left:8px;font-size:14px;font-weight:600;letter-spacing:0;text-align:center}
    .button{display:inline-flex;align-items:center;justify-content:center;min-height:42px;border:1px solid var(--brand);border-radius:7px;background:var(--brand);color:var(--button-ink);padding:9px 14px;font-size:12px;font-weight:650;line-height:1.4;text-decoration:none}
    .button:hover{background:var(--brand-hover)}
    .button.secondary{background:var(--white);border-color:var(--line);color:var(--ink)}
    .button.secondary:hover{background:var(--brand-soft)}
    .filters{display:grid;grid-template-columns:1.65fr .7fr 1fr 1fr auto;gap:12px;align-items:end;background:var(--subtle);padding:18px;border:1px solid var(--line);border-radius:12px}
    .filters>div{min-width:0}
    .filters label{display:block;font-size:11px;font-weight:700;margin-bottom:7px}
    .filters input,.filters select{width:100%;height:42px;border:1px solid var(--line);border-radius:6px;background:var(--white);padding:8px 10px;font-size:12px;color:var(--ink)}
    .filters input::placeholder{color:var(--muted)}
    .finding-category,.finding-rule{min-width:0;border:1px solid var(--line);border-radius:10px;background:var(--white)}
    .finding-category>summary,.finding-rule>summary{display:grid;grid-template-columns:auto minmax(0,1fr) auto;align-items:center;gap:12px;min-height:48px;padding:14px 18px;cursor:pointer;list-style:none}
    .finding-category>summary::-webkit-details-marker,.finding-rule>summary::-webkit-details-marker{display:none}
    .finding-category>summary::before,.finding-rule>summary::before{content:"";width:7px;height:7px;border:solid var(--brand);border-width:0 2px 2px 0;transform:rotate(-45deg)}
    .finding-category[open]>summary::before,.finding-rule[open]>summary::before{transform:rotate(45deg)}
    .group-label{display:flex;align-items:baseline;flex-wrap:wrap;gap:4px 10px;min-width:0;overflow-wrap:anywhere}
    .finding-category>summary strong{font-size:18px}
    .category-description{flex-basis:100%;color:var(--muted);font-size:13px}
    .group-count{color:var(--brand);font-size:12px;font-weight:700;font-variant-numeric:tabular-nums;text-align:right}
    .category-rules,.rule-findings{display:grid;gap:12px;padding:0 16px 16px}
    .finding-rule{background:var(--subtle)}
    .finding-rule>summary strong{font-size:14px}
    .rule-findings .finding{width:100%}
    .result-count{font-size:12px;color:var(--muted);margin:14px 0 18px}
    .findings-list{display:grid;gap:24px}
    .finding{background:var(--white);border:1px solid var(--line);border-radius:var(--radius);padding:28px 30px;scroll-margin-top:20px}
    .finding-top{display:flex;align-items:center;justify-content:space-between;margin-bottom:16px}
    .finding-tags{display:flex;align-items:center;gap:12px}
    .badge{font-size:10px;line-height:1.5;padding:5px 9px;border-radius:5px;font-weight:750;letter-spacing:.25px;text-transform:uppercase}
    .badge.high{background:var(--high-bg);color:var(--high)}
    .badge.medium{background:var(--medium-bg);color:var(--medium)}
    .badge.low{background:var(--low-bg);color:var(--low)}
    .rule-id,.finding-number{font-family:var(--mono);color:var(--muted);font-size:11px}
    .finding-number{border-left:1px solid var(--line);padding-left:12px}
    .permalink{font-family:var(--mono);padding:4px 10px;text-decoration:none;font-size:17px}
    .finding h3{margin-bottom:12px}
    .finding-problem{color:var(--muted);font-size:14px;max-width:940px}
    .location{position:relative;margin:20px 0 16px;background:var(--paper);border-left:3px solid var(--line);padding:14px 17px}
    .location .eyebrow{font-size:9px;letter-spacing:1.2px}
    .location p{margin:4px 0 0;overflow-wrap:anywhere}
    .location code{font-size:12px}
    .line-number{font-size:11px;color:var(--muted);margin-left:14px;display:inline-block}
    .location .full-location{margin-top:6px;color:var(--muted)}
    .full-location code{font-size:10px}
    .text-button{display:inline-block;min-height:32px;border:0;padding:2px 0;margin-top:6px;background:transparent;color:var(--brand);text-decoration:underline;text-underline-offset:3px;font-size:11px;font-weight:650}
    .source-block{border:1px solid var(--line);border-radius:8px;overflow:hidden}
    .source-block .code-label{background:var(--subtle);border-bottom:1px solid var(--line);margin:0;padding:8px 15px}
    .source-block pre{padding:15px 17px;background:var(--code)}
    .code-label{font-size:10px;text-transform:uppercase;letter-spacing:1px;font-weight:700;color:var(--muted);margin-bottom:11px}
    .guidance-grid{display:grid;grid-template-columns:1fr 1fr;gap:36px;margin:25px 0}
    .guidance-grid p{font-size:13px;color:var(--muted);margin-bottom:0}
    .example-heading{display:flex;align-items:baseline;justify-content:space-between;gap:16px;margin:20px 0 12px}
    .example-heading h4{margin-bottom:0}
    .example-heading span{font-size:10px;color:var(--muted)}
    .examples{display:grid;grid-template-columns:1fr 1fr;gap:12px}
    .examples>div{min-width:0;border-radius:8px;border:1px solid var(--line);background:var(--subtle);padding:15px 17px}
    .examples>.after{background:var(--after);border-color:var(--after-line)}
    .after .code-label{color:var(--after-ink)}
    .examples pre code{font-size:12px}
    .verification{margin-top:21px;padding:17px 20px;border-left:3px solid var(--brand);background:var(--brand-soft)}
    .verification h4{font-size:13px}
    .verification p{font-size:13px;color:var(--muted);margin:0}
    .context-note{font-size:12px;color:var(--muted);margin:17px 0}
    .context-note strong{color:var(--ink)}
    .references{border-top:1px solid var(--line);padding-top:14px;font-size:12px}
    .references summary{cursor:pointer;font-weight:600;min-height:28px}
    .references p{margin-top:14px}
    .references ul{padding-left:20px;margin-bottom:0}
    .references li{margin-block:6px}
    .finding-actions{display:flex;align-items:center;gap:14px;margin-top:21px}
    .finding-actions>span{font-size:11px;color:var(--muted)}
    .empty-state{border:1px dashed var(--line);border-radius:var(--radius);background:var(--subtle);padding:38px;max-width:100%}
    .empty-state p{max-width:750px;color:var(--muted)}
    .empty-state h3{font-size:24px}
    .empty-state a{font-size:14px;font-weight:650}
    .manual-section{margin-top:66px;padding:36px;border:1px solid var(--line);border-radius:var(--radius);background:var(--subtle)}
    .section-intro{max-width:800px;color:var(--muted);font-size:14px}
    .checklist{padding:0;margin:26px 0 0;list-style:none;display:grid;grid-template-columns:1fr 1fr;gap:0 30px}
    .checklist li{border-top:1px solid var(--line);padding:16px 0;font-size:13px}
    .checklist label{display:flex;align-items:flex-start;gap:12px;cursor:pointer}
    .checklist input{flex-shrink:0;width:18px;height:18px;margin:2px 0 0;accent-color:var(--brand)}
    .small-note{font-size:11px;color:var(--muted);margin:14px 0 0}
    .scope-section{margin-top:55px}
    .scope-grid{display:grid;grid-template-columns:1fr 1fr;gap:42px;margin-top:28px}
    .scope-grid h3{font-size:15px;margin-bottom:14px}
    .scope-grid p{color:var(--muted);font-size:13px}
    .path-list{font-size:13px;margin:0;padding-left:20px;overflow-wrap:anywhere}
    .path-list li{padding-bottom:8px}
    .file-inventory{border-top:1px solid var(--line);margin-top:20px;padding-top:16px;font-size:12px}
    .file-inventory summary{min-height:34px;cursor:pointer;font-weight:650}
    .file-inventory ul{margin-top:12px}
    .footer{display:flex;justify-content:space-between;gap:24px;color:var(--muted);border-top:1px solid var(--line);padding-block:25px;margin-top:42px;font-size:10px}
    .copy-feedback:not(:empty){position:fixed;bottom:24px;left:50%;transform:translateX(-50%);max-width:calc(100% - 40px);padding:12px 20px;border-radius:8px;background:var(--ink);color:var(--paper);font-size:13px;box-shadow:0 4px 20px #00000020;z-index:3}
    .skip-link{position:absolute;left:20px;top:-100px;padding:12px;background:var(--white);z-index:10}
    .skip-link:focus{top:12px}
    .sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}
    dialog{border:1px solid var(--line);border-radius:14px;padding:28px;max-width:660px;width:calc(100% - 32px);color:var(--ink);background:var(--white)}
    dialog::backdrop{background:#00000088}
    dialog h2{font-size:22px}
    dialog p{font-size:14px;color:var(--muted)}
    dialog textarea{width:100%;margin-bottom:18px;padding:12px;border:1px solid var(--line);border-radius:6px;font-family:var(--mono);font-size:12px}
    
    .source-current{background:var(--brand-soft);color:var(--ink);font-weight:650}
    
    @media(max-width:980px){.wrap{width:calc(100% - 48px)}
    .hero{gap:34px}
    .hero h1{font-size:43px}
    .summary-panel h2{font-size:25px}
    .filters{grid-template-columns:1.5fr 1fr 1fr}
    .filters .search-field{grid-column:span 2}
    .stat{padding:16px}
    .stat:before{right:16px;top:19px}
    .stat-label{font-size:11px}
    .masthead nav{gap:17px;font-size:12px}
    .examples pre code{font-size:11px}
    }
    
    @media(max-width:650px){.wrap{width:calc(100% - 32px)}
    .masthead{display:block;padding-block:20px}
    .masthead nav{margin-top:22px;gap:21px;flex-wrap:wrap}
    .hero{grid-template-columns:1fr;gap:28px;padding-block:35px 27px}
    .hero h1{font-size:40px}
    .hero-description{font-size:14px}
    .summary-panel{padding-left:18px}
    .summary-panel h2{max-width:none;font-size:25px}
    .summary-panel .timestamp{margin-top:15px}
    .stats{grid-template-columns:1fr 1fr}
    .stat strong{font-size:34px}
    .scope-note{margin-bottom:36px}
    .section-heading{align-items:flex-start;flex-direction:column;gap:15px}
    h2{font-size:25px}
    .filters{grid-template-columns:1fr 1fr;padding:14px}
    .filters .search-field{grid-column:span 2}
    .filters>div:nth-child(4){grid-column:span 2}
    .filters>.button{grid-column:span 2}
    .finding-category>summary,.finding-rule>summary{padding:12px;column-gap:9px;grid-template-columns:auto minmax(0,1fr)}
    .group-count{grid-column:2;text-align:left}
    .category-rules,.rule-findings{padding:0 8px 8px}
    .finding{padding:20px 18px}
    .finding h3{font-size:22px}
    .finding-tags{gap:8px}
    .badge{font-size:9px}
    .location{padding:12px}
    .line-number{display:block;margin:4px 0 0}
    .guidance-grid,.examples,.scope-grid,.checklist{grid-template-columns:1fr;gap:18px}
    .guidance-grid{margin-block:21px}
    .example-heading{align-items:flex-start;flex-direction:column;gap:5px}
    .finding-actions{align-items:flex-start;flex-direction:column;gap:7px}
    .manual-section{padding:25px 20px;margin-top:40px}
    .checklist{gap:0}
    .footer{flex-direction:column;gap:6px}
    .empty-state{padding:25px}
    .source-block pre{padding:12px}
    .examples pre code{font-size:12px}
    }
    
    @media(prefers-reduced-motion:reduce){html{scroll-behavior:auto}
    }
    
    @media print{@page{margin:15mm}
    body{font-size:10pt;background:var(--white);color:#000}
    .wrap{width:100%}
    .masthead{padding-top:0;padding-bottom:15px}
    .masthead nav,.interactive,.skip-link,.permalink,.copy-feedback,dialog,noscript,#no-matches{display:none!important}
    .hero{gap:30px;padding:25px 0}
    .hero h1{font-size:33pt}
    .hero-description{font-size:10pt}
    .summary-panel h2{font-size:20pt}
    .stats{gap:8px}
    .stat{padding:12px}
    .stat strong{font-size:25pt}
    .scope-note{margin-bottom:25px}
    .finding{break-inside:auto;margin-bottom:20px;border-color:var(--line);padding:18px}
    .finding[hidden]{display:block!important}
    .finding h3,.finding-top,.location,.guidance-grid,.source-block,.examples,.verification,.context-note{break-inside:avoid}
    .finding h3{font-size:17pt}
    .finding p{font-size:9pt}
    .finding-actions{display:none}
    .findings-list{display:block}
    .finding-category,.finding-rule{display:block!important;margin-bottom:14px;border:0}
    .finding-category>summary,.finding-rule>summary{display:block;min-height:0;padding:6px 0;break-after:avoid}
    .finding-category>summary::before,.finding-rule>summary::before,.filtered-count{display:none!important}
    .category-rules,.rule-findings{display:block;padding:0}
    .finding-category::details-content,.finding-rule::details-content{content-visibility:visible}
    .references{display:block}
    .references>*{display:block}
    .references summary{list-style:none}
    .references p,.references ul{display:block!important}
    .manual-section{margin-top:30px;padding:22px;break-inside:avoid}
    .scope-section{margin-top:30px}
    .footer{margin-top:25px}
    a{color:inherit}
    pre code,.examples pre code{font-size:8pt}
    .examples{gap:10px}
    .section-heading{break-after:avoid}
    .file-inventory .path-list,.file-inventory>*{display:block!important}
    .badge,.after,.verification,.stat{-webkit-print-color-adjust:exact;print-color-adjust:exact}
    }
    

    @media(prefers-color-scheme:dark){:root:not([data-theme="light"]){color-scheme:dark;--ink:#eceef0;--muted:#b8bec5;--paper:#191b1e;--white:#25282c;--line:#454a50;--brand:#ffad78;--brand-hover:#ffbe95;--brand-soft:#382a24;--high:#ff9ab0;--high-bg:#3b252e;--medium:#f4ca7b;--medium-bg:#3a3023;--low:#9acbf2;--low-bg:#253442;--subtle:#202328;--code:#1c1f22;--after:#26352b;--after-line:#456b51;--after-ink:#b0e4b8;--focus:#8db4ff}}
    :root[data-theme="dark"]{color-scheme:dark;--ink:#eceef0;--muted:#b8bec5;--paper:#191b1e;--white:#25282c;--line:#454a50;--brand:#ffad78;--brand-hover:#ffbe95;--brand-soft:#382a24;--high:#ff9ab0;--high-bg:#3b252e;--medium:#f4ca7b;--medium-bg:#3a3023;--low:#9acbf2;--low-bg:#253442;--subtle:#202328;--code:#1c1f22;--after:#26352b;--after-line:#456b51;--after-ink:#b0e4b8;--focus:#8db4ff}
    @media(prefers-color-scheme:dark){:root:not([data-theme="light"]){--button-ink:#20160f}}
    :root[data-theme="dark"]{--button-ink:#20160f}
    .finding,.stat,.filters,.examples>div,.source-block,.manual-section,.empty-state{min-width:0}
    .finding-tags{flex-wrap:wrap}
    .location code,.path-list code,.coverage-alert code{overflow-wrap:anywhere}
    .filters select{min-width:0;text-overflow:ellipsis}
    @media(max-width:650px){.header-actions{gap:12px}.masthead nav{margin-top:0}.theme-control{margin-top:14px}.finding-top{align-items:flex-start}.finding-number{padding-left:8px}}

    @media print{:root,:root[data-theme="dark"]{color-scheme:light;--ink:#111;--muted:#333;--paper:#fff;--white:#fff;--line:#aaa;--brand:#8b390e;--brand-soft:#fff;--high:#7a1630;--high-bg:#fff;--medium:#614000;--medium-bg:#fff;--low:#204c70;--low-bg:#fff;--subtle:#fff;--code:#fff;--after:#fff;--after-line:#aaa;--after-ink:#111}body{background:#fff!important;color:#111!important}.finding[hidden]{display:block!important}.source-block pre,.examples pre{white-space:pre-wrap;overflow-wrap:anywhere}.theme-control{display:none!important}}
    """#

    private static let script = #"""
    (() => {
      'use strict';
      const theme = document.getElementById('theme');
      const applyTheme = value => {
        if (value === 'light' || value === 'dark') document.documentElement.dataset.theme = value;
        else delete document.documentElement.dataset.theme;
        theme.value = value;
      };
      let savedTheme = 'system';
      try { savedTheme = localStorage.getItem('inclui-report-theme') || 'system'; } catch (_) {}
      applyTheme(['system', 'light', 'dark'].includes(savedTheme) ? savedTheme : 'system');
      theme.addEventListener('change', () => {
        applyTheme(theme.value);
        try { localStorage.setItem('inclui-report-theme', theme.value); } catch (_) {}
      });
      const cards = Array.from(document.querySelectorAll('.finding'));
      const categories = Array.from(document.querySelectorAll('.finding-category'), element => ({
        element,
        rules: Array.from(element.querySelectorAll('.finding-rule'), group => ({
          element: group,
          cards: Array.from(group.querySelectorAll('.finding'))
        }))
      }));
      const disclosures = document.querySelectorAll('.finding-category, .finding-rule');
      const search = document.getElementById('search');
      const severity = document.getElementById('severity-filter');
      const rule = document.getElementById('rule-filter');
      const file = document.getElementById('file-filter');
      const normalize = value => value.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLocaleLowerCase('pt-BR');
      const searchable = new Map(cards.map(card => [card, normalize(card.textContent)]));
      const count = document.getElementById('result-count');
      const updateGroup = (element, matches, total) => {
        element.hidden = matches === 0;
        const filteredCount = element.querySelector('summary .filtered-count');
        filteredCount.hidden = matches === total;
        filteredCount.textContent = `${matches} de `;
      };
      let openBeforeFiltering;
      const filter = () => {
        const terms = normalize(search.value).trim().split(/\s+/).filter(Boolean);
        const filtering = Boolean(terms.length || severity.value || rule.value || file.value);
        if (filtering && !openBeforeFiltering) {
          openBeforeFiltering = Array.from(disclosures, element => [element, element.open]);
        }
        let visible = 0;
        const matchingRules = [];
        categories.forEach(category => {
          let categoryVisible = 0;
          let categoryTotal = 0;
          category.rules.forEach(group => {
            let ruleVisible = 0;
            group.cards.forEach(card => {
              const matches = (!severity.value || card.dataset.severity === severity.value)
                && (!rule.value || card.dataset.rule === rule.value)
                && (!file.value || card.dataset.file === file.value)
                && terms.every(term => searchable.get(card).includes(term));
              card.hidden = !matches;
              if (matches) ruleVisible += 1;
            });
            updateGroup(group.element, ruleVisible, group.cards.length);
            if (ruleVisible) matchingRules.push(group.element);
            categoryVisible += ruleVisible;
            categoryTotal += group.cards.length;
          });
          updateGroup(category.element, categoryVisible, categoryTotal);
          if (filtering && categoryVisible) category.element.open = true;
          visible += categoryVisible;
        });
        if (filtering && matchingRules.length === 1) matchingRules[0].open = true;
        if (!filtering && openBeforeFiltering) {
          openBeforeFiltering.forEach(([element, open]) => { element.open = open; });
          openBeforeFiltering = undefined;
        }
        count.textContent = `${visible} de ${cards.length} ocorrências`;
        document.getElementById('no-matches').hidden = cards.length === 0 || visible > 0;
      };
      const reset = () => {
        search.value = severity.value = rule.value = file.value = '';
        filter();
        search.focus();
      };
      search.addEventListener('input', filter);
      [severity, rule, file].forEach(control => control.addEventListener('change', filter));
      document.getElementById('clear-filters').addEventListener('click', reset);
      document.getElementById('reset-empty').addEventListener('click', reset);
      const revealFinding = () => {
        if (!/^#finding-\d+$/.test(location.hash)) return;
        const card = document.getElementById(location.hash.slice(1));
        if (!card) return;
        if (card.hidden) {
          search.value = severity.value = rule.value = file.value = '';
          filter();
        }
        card.closest('.finding-category').open = true;
        card.closest('.finding-rule').open = true;
        requestAnimationFrame(() => card.scrollIntoView());
      };
      window.addEventListener('hashchange', revealFinding);
      document.getElementById('print-report').addEventListener('click', () => window.print());
      const feedback = document.getElementById('copy-feedback');
      const copyDialog = document.getElementById('copy-dialog');
      const copyField = document.getElementById('copy-text');
      let feedbackTimer;
      const announce = message => {
        clearTimeout(feedbackTimer);
        feedback.textContent = message;
        feedbackTimer = setTimeout(() => { feedback.textContent = ''; }, 6000);
      };
      const copy = async (text, trigger, message) => {
        try {
          if (!navigator.clipboard || !navigator.clipboard.writeText) throw new Error('Clipboard unavailable');
          await navigator.clipboard.writeText(text);
          announce(message);
        } catch (_) {
          const temporary = document.createElement('textarea');
          temporary.value = text;
          temporary.setAttribute('aria-label', 'Texto para copiar');
          temporary.style.position = 'fixed';
          temporary.style.opacity = '0';
          document.body.appendChild(temporary);
          temporary.select();
          let copied = false;
          try { copied = document.execCommand('copy'); } catch (_) { /* Use the manual fallback below. */ }
          temporary.remove();
          trigger.focus();
          if (copied) { announce(message); return; }
          copyField.value = text;
          if (typeof copyDialog.showModal === 'function') copyDialog.showModal();
          else copyDialog.setAttribute('open', '');
          copyField.focus();
          copyField.select();
        }
      };
      document.getElementById('close-copy').addEventListener('click', () => {
        if (typeof copyDialog.close === 'function') copyDialog.close();
        else copyDialog.removeAttribute('open');
      });
      cards.forEach(card => {
        const locationButton = card.querySelector('.copy-location');
        locationButton.addEventListener('click', () => copy(card.querySelector('.full-location').textContent, locationButton, 'Localização copiada.'));
        const ticketButton = card.querySelector('.copy-ticket');
        ticketButton.addEventListener('click', () => copy(card.querySelector('.ticket-source').textContent, ticketButton, 'Resumo copiado para sua tarefa.'));
      });
      // Print the full report even when filters are active, then restore the view.
      let printDetails = [];
      window.addEventListener('beforeprint', () => {
        printDetails = Array.from(document.querySelectorAll('.finding-category, .finding-rule, .references, .file-inventory')).map(item => [item, item.open]);
        printDetails.forEach(([item]) => { item.open = true; });
      });
      window.addEventListener('afterprint', () => {
        printDetails.forEach(([item, open]) => { item.open = open; });
      });
      // Reveal controls only after their behavior is ready; the report itself needs no script.
      document.querySelectorAll('.interactive').forEach(element => { element.hidden = false; });
      if (!cards.length) document.querySelector('.filters').hidden = true;
      filter();
      revealFinding();
    })();
    """#
}
