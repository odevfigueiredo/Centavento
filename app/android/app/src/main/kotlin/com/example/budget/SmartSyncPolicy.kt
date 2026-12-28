package br.com.jonatha.lume

import java.security.MessageDigest
import java.text.Normalizer
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Strict prefilter. Transaction interpretation belongs to the Dart engine. */
internal object SmartSyncPolicy {
    const val batchSize = 50
    const val maxPending = 500
    const val maxHistory = 4096
    const val day = 86_400_000L

    private val marks = Regex("""[\p{M}\p{Cf}\u0000-\u0008\u000B\u000C\u000E-\u001F]+""")
    private val spaces = Regex("""[\p{Z}\s]+""")
    private val secret = Regex(
        """\b(cod(?:igo)?s?|otp|totp|i?token|2fa|sms|senhas?|password|passcode|pin|cvv|cvc|""" +
            """autenticacao|autenticador|reconhece (?:essa|esta)|""" +
            """verificacao|validacao|seguranca|login|acesso|dispositivo novo|chave de seguranca|""" +
            """nao (?:compartilhe|informe|divulgue)|confirme (?:o |a |sua |seu )?(?:identidade|""" +
            """operacao|compra|pix|pagamento|transferencia)|verification|security|two.factor|""" +
            """one.time|https?|www)\b|(?<![a-z0-9])(?:\d[ -]?){12,18}\d(?![a-z0-9])"""
    )
    private val noise = Regex(
        """\b(oferta|oferecemos|promocao|aproveite|ganhe|concorra|desconto|cupom|""" +
            """emprestimo|pre.aprovad[ao]|simule|contrate|vence|vencera|vencimento|""" +
            """lembrete|vencid[ao]|pague|compre|receba|solicite|invista|fatura (?:fechou|fechada|aberta|disponivel)|""" +
            """esta vencendo|vai vencer|pedido de (?:pix|pagamento)|solicitacao de pix|aguardando pagamento|""" +
            """disponivel para pagamento|cobranca recebida|sorteio|resgate agora|""" +
            """limite disponivel|elegivel|voce pode|faca (?:um |uma )?(?:pix|compra)|""" +
            """conversa|mensagem (?:de|recebida|pessoal)|chat)\b"""
    )
    private val movement = Regex(
        """\b(compras?|comprou|cartao|debito|pix|transferencia|transferiu|transferid[ao]|ted|doc|pagamentos?|""" +
            """pagou|pag[ao]s?|boleto|deposito|depositou|saque|sacou|recebimento|""" +
            """recebeu|recebid[ao]|enviou|enviad[ao]|salario|proventos|folha salarial|cashback|rendimentos?|""" +
            """depositad[ao]|taxa cobrada|taxa debitada|""" +
            """rendeu|tarifa|juros|estorno|estornad[ao]|reembolso|reembolsad[ao]|""" +
            """devolucao|devolvid[ao]|autorizacao|transacao|debitad[ao]|creditad[ao]|""" +
            """entrada|saida|cobranca|purchase|payment|refund|transfer|withdrawal|deposit)\b"""
    )
    private val evidence = Regex(
        """(?:[$€£]|\b(?:brl|usd|eur|gbp|cad|ars|aud|chf|mxn|reais|real|dolares|euros|aprovad[ao]|confirmad[ao]|""" +
            """realizad[ao]|recebid[ao]|recebeu|enviad[ao]|efetuad[ao]|concluid[ao]|""" +
            """recusad[ao]|negad[ao]|cancelad[ao]|estornad[ao]|pendente|em analise|""" +
            """approved|declined|cancelled|pending)\b)"""
    )

    fun normalize(input: String): String {
        val normalized = Normalizer.normalize(input, Normalizer.Form.NFKD)
        return spaces.replace(marks.replace(normalized, ""), " ").trim().lowercase(Locale.ROOT)
    }

    fun financial(input: String): Boolean {
        // Never truncate a message before scanning it for authentication material.
        if (input.isBlank() || input.length > 4096) return false
        val text = normalize(input)
        return !secret.containsMatchIn(text) && !noise.containsMatchIn(text) &&
            movement.containsMatchIn(text) && evidence.containsMatchIn(text)
    }

    fun allowed(
        enabled: Boolean,
        granted: Boolean,
        ownPackage: String,
        source: String,
        pinned: String?,
        installed: String?
    ) = enabled && granted && source != ownPackage && !pinned.isNullOrEmpty() && installed == pinned

    fun hash(value: String) = digest(value.toByteArray(Charsets.UTF_8))

    fun digest(bytes: ByteArray): String {
        val hex = "0123456789abcdef"
        return buildString {
            for (b in MessageDigest.getInstance("SHA-256").digest(bytes)) {
                append(hex[(b.toInt() and 255) ushr 4])
                append(hex[b.toInt() and 15])
            }
        }
    }

    // A reused notification key is not a transaction ID. Preserve changes and
    // separate purchases even when their displayed amounts are identical.
    fun eventId(key: String, whenPosted: Long, content: String) =
        hash("$key:$whenPosted:" + normalize(content))
}

/** Non-exportable AndroidKeyStore key in production. AAD binds ciphertext to its purpose. */
internal class SmartSyncCipher(private val key: SecretKey) {
    fun seal(purpose: String, data: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, key)
        check(cipher.iv.size == 12)
        cipher.updateAAD(purpose.toByteArray(Charsets.UTF_8))
        return cipher.iv + cipher.doFinal(data)
    }

    fun open(purpose: String, record: ByteArray): ByteArray {
        require(record.size >= 28)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, record, 0, 12))
        cipher.updateAAD(purpose.toByteArray(Charsets.UTF_8))
        return cipher.doFinal(record, 12, record.size - 12)
    }
}
