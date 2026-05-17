/**
 * AI-generated qualitative observation for the Weekly Executive Brief.
 *
 * Calls Claude with the deterministic facts already on the tile and asks for
 * 1-2 sentences of qualitative commentary — concentration risk, momentum
 * shift, what to watch — never restating the figures. Output is then run
 * through a strict validation gate: any output that introduces a dollar
 * figure, percentage, banned vocabulary, or other AI tells is rejected and
 * the caller falls back to the deterministic-only summary.
 *
 * Built 2026-05-09 to layer AI back into the brief after the 4/18
 * hallucination incident. Validation gate is the safety net — Claude is
 * never trusted as a fact source, only as a commentary layer on facts the
 * tile already shows.
 */
public class SalesBriefAiCommentary {

    // Output sanity bounds — reject anything too short to be useful or too
    // long to fit the tile.
    private static final Integer MIN_LENGTH = 30;
    private static final Integer MAX_LENGTH = 400;

    // Banned vocabulary — Ralph Pucci voice rules. Pieces, not products;
    // works, not items.
    private static final Set<String> BANNED_WORDS = new Set<String>{
        'product', 'products', 'item', 'items', 'unit', 'units',
        'commodity', 'commodities', 'inventory', 'sku', 'skus'
    };

    /**
     * Generate the commentary sentence. Returns null if Claude fails, the
     * API key is not configured, or the output fails validation. Caller
     * should fall back to deterministic-only on null.
     */
    public static String generate(SalesBriefDataService.SalesBriefData d) {
        if (d == null) return null;

        String prompt = buildPrompt(d);
        String raw = ClaudeApiService.generateText(prompt);
        if (String.isBlank(raw)) {
            System.debug(LoggingLevel.WARN,
                'SalesBriefAiCommentary: Claude returned blank — falling back.');
            return null;
        }

        String cleaned = cleanOutput(raw);
        String reason = validate(cleaned);
        if (reason != null) {
            System.debug(LoggingLevel.WARN,
                'SalesBriefAiCommentary: rejected output [' + reason + '] — '
                + 'raw: ' + raw);
            return null;
        }

        return cleaned;
    }

    // ── Prompt ────────────────────────────────────────────────────────────

    @TestVisible
    private static String buildPrompt(SalesBriefDataService.SalesBriefData d) {
        String facts = factsBlock(d);

        return
            'You are an analyst writing a one-sentence qualitative observation for '
            + 'a sales dashboard at Ralph Pucci International, a luxury collectible '
            + 'design gallery (NY/Miami/LA, 70-year history, ~25 artists across '
            + 'furniture, sculpture, fine art, photography).\n\n'

            + 'The dashboard tile already displays these facts:\n'
            + facts + '\n\n'

            + 'Write ONE sentence (max two) of qualitative observation about what '
            + 'the data implies — concentration risk, momentum shift, top-of-funnel '
            + 'health, follow-up priority, distributional pattern. Be specific to '
            + 'this data, not generic.\n\n'

            + 'HARD RULES (output is automatically rejected if violated):\n'
            + '- Do NOT include any dollar figure (no "$", no numbers with K/M).\n'
            + '- Do NOT include any percentage (no "%").\n'
            + '- Do NOT name any specific client, designer, artist, or sales rep.\n'
            + '- Do NOT use the words: product, item, unit, commodity, inventory, SKU.\n'
            + '- Do NOT use exclamation points, em dashes with spaces, or bullet points.\n'
            + '- No preamble, no "here is" framing — output only the sentence.\n\n'

            + 'Voice: sophisticated, gallery-professional, precise. Never salesy. '
            + 'Think exhibition catalog, not corporate newsletter.\n\n'

            + 'Example tone (illustrative, do not copy): "The pipeline is heavily '
            + 'concentrated in the top quote; closure of that single deal would '
            + 'meaningfully shift the quarter, while the rest of the formal stage '
            + 'remains thin."\n\n'

            + 'Output the sentence only.';
    }

    @TestVisible
    private static String factsBlock(SalesBriefDataService.SalesBriefData d) {
        List<String> lines = new List<String>();

        // Pipeline
        lines.add('- Pipeline in Formal Quote: '
            + SalesBriefRichTextBuilder.formatCurrencyCompact(d.pipelineFormalQuoteValue)
            + ' across ' + d.pipelineFormalQuoteCount + ' deals');

        // Pipeline flow
        Integer thisWk = d.quotesEnteringFormalThisWeek;
        Integer lastWk = d.quotesEnteringFormalLastWeek;
        Integer pct = (d.pipelineFlowChangePercent != null)
            ? d.pipelineFlowChangePercent.intValue() : 0;
        lines.add('- Quotes entering Formal Quote stage: ' + thisWk
            + ' this week vs ' + lastWk + ' last week ('
            + (pct >= 0 ? '+' : '') + pct + '%)');

        // Activity
        lines.add('- Sales closed this week: ' + d.salesThisWeek
            + ' (all-time weekly avg ' + format1(d.salesAllTimeAvg) + ')');
        lines.add('- New leads this week: ' + d.newLeadsThisWeek
            + ' (all-time weekly avg ' + format1(d.leadsAllTimeAvg) + ')');

        // Top opps shape — counts only, no names/figures Claude could echo
        Integer nTop = d.topFormalQuoteOpps != null ? d.topFormalQuoteOpps.size() : 0;
        if (nTop > 0) {
            Decimal topAmt = d.topFormalQuoteOpps[0].amount != null
                ? d.topFormalQuoteOpps[0].amount : 0;
            Decimal totalTop = 0;
            for (SalesBriefDataService.PriorityOpp po : d.topFormalQuoteOpps) {
                if (po.amount != null) totalTop += po.amount;
            }
            Decimal topShare = totalTop > 0 ? (topAmt / totalTop * 100).setScale(0) : 0;
            lines.add('- Top ' + nTop + ' Formal Quote opps shown on the tile; '
                + 'the largest represents ' + topShare.intValue() + '% of that top-' + nTop + ' total');
        }

        // Top performers
        Integer nPerf = d.topPerformers != null ? d.topPerformers.size() : 0;
        lines.add('- Reps with closed/won deals this week: ' + nPerf);

        return String.join(lines, '\n');
    }

    private static String format1(Decimal v) {
        if (v == null) return '0';
        return v.setScale(1).toPlainString();
    }

    // ── Output cleaning ──────────────────────────────────────────────────

    @TestVisible
    private static String cleanOutput(String raw) {
        if (raw == null) return null;
        String s = raw.trim();

        // Strip surrounding quotes the model sometimes wraps the sentence in
        if (s.startsWith('"') && s.endsWith('"') && s.length() > 2) {
            s = s.substring(1, s.length() - 1).trim();
        }

        // Strip any leading "Output:" or "Observation:" labels
        for (String prefix : new List<String>{ 'Output:', 'Observation:', 'Commentary:' }) {
            if (s.toLowerCase().startsWith(prefix.toLowerCase())) {
                s = s.substring(prefix.length()).trim();
            }
        }

        return s;
    }

    // ── Validation gate ──────────────────────────────────────────────────

    /**
     * Returns null if the output is acceptable, or a short reason string
     * if it should be rejected.
     */
    @TestVisible
    private static String validate(String s) {
        if (String.isBlank(s)) return 'blank';
        if (s.length() < MIN_LENGTH) return 'too short';
        if (s.length() > MAX_LENGTH) return 'too long';

        // Punctuation tells
        if (s.contains('!')) return 'exclamation point';
        if (s.contains(' — ')) return 'em dash with spaces';
        if (s.contains('• ') || s.contains('* ')) return 'bullet point';

        // Forbidden literal characters — the prompt explicitly bans figures
        if (s.contains('$')) return 'contains dollar sign';
        if (s.contains('%')) return 'contains percent sign';

        // Banned vocabulary — whole-word match, case-insensitive
        String lower = s.toLowerCase();
        for (String banned : BANNED_WORDS) {
            if (containsWord(lower, banned)) return 'banned word: ' + banned;
        }

        // Numeric tokens with K/M suffix (e.g., "$462K" stripped of $, or "462K"
        // appearing standalone) — reject; we asked for no figures.
        if (Pattern.compile('(?i)\\b\\d+(\\.\\d+)?[KM]\\b').matcher(s).find()) {
            return 'compact currency token';
        }

        return null;
    }

    /**
     * Whole-word substring match. lower is already lowercased.
     */
    @TestVisible
    private static Boolean containsWord(String lower, String word) {
        Pattern p = Pattern.compile('\\b' + word + '\\b');
        return p.matcher(lower).find();
    }
}