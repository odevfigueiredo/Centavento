package br.com.jonatha.lume

import javax.crypto.KeyGenerator
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Synthetic fixtures only. No notification in this file represents an official format. */
class SmartSyncPolicyTest {
    @Test fun onlyAnAuthorizedSourceWithItsEnrolledSignatureCanPass() {
        fun allows(
            enabled: Boolean = true,
            granted: Boolean = true,
            source: String = "test.bank",
            pinned: String? = "signature-a",
            installed: String? = "signature-a"
        ) = SmartSyncPolicy.allowed(enabled, granted, "test.local", source, pinned, installed)
        assertTrue(allows())
        assertFalse(allows(enabled = false))
        assertFalse(allows(granted = false))
        assertFalse(allows(source = "test.local"))
        assertFalse(allows(pinned = null))
        assertFalse(allows(installed = null))
        assertFalse(allows(installed = "signature-b"))
    }

    @Test fun acceptsCandidatesIncludingUnsettledEventsForTheEngine() {
        listOf(
            "Compra aprovada no crédito. R$ 1.250,90",
            "Compra em 3x de 89,90 reais",
            "Compra no débito BRL 89,90",
            "Você recebeu um PIX de R$ 10,00",
            "Pagamento de fatura realizado",
            "PIX enviado",
            "PIX recebido de R$ 12,00 E2E E12345678202601010000abcdef",
            "Você comprou 10 reais no débito",
            "Compra no cartão GBP 25.00",
            "Transferência recebida",
            "Compra recusada",
            "Compra cancelada",
            "Autorização pendente de US$ 12.00",
            "Reembolso confirmado",
            "Depósito de R$ 300,00",
            "Tarifa de R$ 0,35"
        ).forEach { assertTrue(it, SmartSyncPolicy.financial(it)) }
    }

    @Test fun rejectsAuthenticationEvenWhenTheTextIncludesAnAmount() {
        listOf(
            "Código de autenticação 000000 para compra de R$ 30,00",
            "Senha 000000 para o Pix de R$ 15,00",
            "PIX R$ 1,00. OTP 000000",
            "Pix de R$ 19,90. iToken 000000",
            "Pix de R$ 19,90. 2FA 000000",
            "Compra de R$ 20,00. Cód\u200bigo 000000",
            "Seu token 000000 para compra aprovada de R$ 1,00",
            "Compra aprovada R$ 1,00 1111 1111 1111 1111",
            "Não compartilhe o código para seu Pix de R$ 1,00",
            "Pagamento de R$ 1,00. Acesse https://example.invalid",
            "Compra de R$ 2,00" + " ".repeat(4100) + "OTP 000000"
        ).forEach { assertFalse(it, SmartSyncPolicy.financial(it)) }
    }

    @Test fun ignoresPromotionsAndNonFinancialMessages() {
        listOf(
            "Oferta de compra, ganhe R$ 20,00 de cashback",
            "Pague agora a fatura de R$ 10,00",
            "Seu boleto de R$ 20,00 vence amanhã",
            "Pedido de PIX de R$ 20,00",
            "Receba cashback de R$ 1,00.",
            "Empréstimo pré-aprovado de R$ 500,00",
            "Mensagem de teste sobre compra de R$ 20,00",
            "Saldo disponível de R$ 4,00",
            "Você já almoçou?",
            ""
        ).forEach { assertFalse(it, SmartSyncPolicy.financial(it)) }
    }

    @Test fun replaysCollapseButUpdatesAndNewPurchasesRemainDistinct() {
        val initial = SmartSyncPolicy.eventId("id", 1, "Compra aprovada R$ 50")
        assertEquals(initial, SmartSyncPolicy.eventId("id", 1, " COMPRA  APROVADA  R$ 50 "))
        assertNotEquals(initial, SmartSyncPolicy.eventId("id", 1, "Compra cancelada R$ 50"))
        assertNotEquals(initial, SmartSyncPolicy.eventId("id", 2, "Compra aprovada R$ 50"))
        assertNotEquals(initial, SmartSyncPolicy.eventId("id2", 1, "Compra aprovada R$ 50"))
    }

    @Test fun encryptionUsesUniqueNoncesAndRefusesTamperingOrRecordSwaps() {
        val cipher = SmartSyncCipher(KeyGenerator.getInstance("AES").generateKey())
        val data = "financial-event".toByteArray()
        val sealed = cipher.seal("event-a", data)
        assertFalse(sealed.contentEquals(cipher.seal("event-a", data)))
        assertArrayEquals(data, cipher.open("event-a", sealed))
        assertTrue(runCatching { cipher.open("event-b", sealed) }.isFailure)
        sealed[sealed.lastIndex] = (sealed.last().toInt() xor 1).toByte()
        assertTrue(runCatching { cipher.open("event-a", sealed) }.isFailure)
        assertTrue(runCatching { cipher.open("event-a", ByteArray(27)) }.isFailure)
    }
}
