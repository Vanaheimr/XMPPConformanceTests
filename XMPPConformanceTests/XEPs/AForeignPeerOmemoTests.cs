/*
 * Copyright (c) 2010-2027 GraphDefined GmbH <achim.friedland@graphdefined.com>
 * This file is part of Ratatoskr <https://www.github.com/Vanaheimr/Ratatoskr>
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

#region Usings

using System.Collections.Concurrent;
using System.Xml.Linq;

using NUnit.Framework;

using org.GraphDefined.Vanaheimr.Ratatoskr;

#endregion

namespace org.GraphDefined.Vanaheimr.Ratatoskr.Tests
{

    /// <summary>
    /// XEP-0384 between two people who are not there at the same time.
    /// </summary>
    /// <remarks>
    /// The encrypted room round has both of them present, and so do the oracle's
    /// questions. This is the other half of what a messenger is for, and most of
    /// it is the server's doing: whether it keeps a message without a
    /// <c>&lt;body/&gt;</c> for somebody who is away, and at which moment it
    /// hands it over.
    ///
    /// What is peculiar to a counterpart the derived classes lay down.
    /// </remarks>
    public abstract class AForeignPeerOmemoTests : AForeignPeerTests
    {

        #region Helper functions

        /// <summary>
        /// Waits until nobody is signed in under this address any more.
        /// </summary>
        /// <remarks>
        /// Having closed a stream is not being gone, for the same reason that
        /// being connected is not being visible: the server handles it at a
        /// moment of its own. An IQ to a full address nobody holds is answered
        /// with an error by the server itself (RFC 6121, section 8.5.3.2.3), and
        /// by a client that is still there with a result.
        /// </remarks>
        private async Task WaitUntilGoneAsync(XMPPClient asking, JID whom)
        {

            var until = DateTime.UtcNow + TimeSpan.FromSeconds(10);

            while (DateTime.UtcNow < until)
            {

                var answer = await asking.SendIqAsync(whom,
                                                      "get",
                                                      new XElement(XName.Get("ping", "urn:xmpp:ping")));

                if (answer?.Attribute("type")?.Value == "error")
                    return;

                await Task.Delay(100);

            }

            Assert.Fail($"{PeerName} still has {whom} signed in, so nothing sent now would be put aside.");

        }

        #endregion


        #region 1. What was sent encrypted while nobody was there is read on return

        /// <summary>
        /// Bob goes, Alice writes to him for the first time, Bob comes back with
        /// the keys he had.
        /// </summary>
        /// <remarks>
        /// <b>The server hands over what it kept on the first presence, and
        /// once.</b> That is before the connection counts as connected, so keys
        /// taken in hand afterwards come too late for exactly these messages -
        /// which is what <see cref="XMPPClient.UseOmemo"/> is for, and why it is
        /// called before connecting here.
        ///
        /// <b>The first message ever, and not one of many</b>: it carries the key
        /// exchange, spends a prekey, and needs the secret half of a bundle that
        /// was published by a run that has ended. The keys go through a file for
        /// that reason - two clients sharing an object would be one run.
        ///
        /// Two messages, because both carry the key exchange (XEP-0384, section
        /// 4.3), and the second has to be recognised as belonging to the first.
        ///
        /// <b>And Bob does not have to say anything for that to end.</b> His client
        /// answers with an empty message (section 6, D161), and what is asked here
        /// is whether a server hands on a message in which it can see nothing.
        ///
        /// <b>Bob may not return before the server is done with both.</b> It
        /// needs a moment to put a message aside, and one put aside just after
        /// his first presence waits for the next one. The first version of this
        /// round did not wait and was red in one run of many: ejabberd had
        /// stored the first message 26 ms too late.
        ///
        /// The spent prekey is asked about at the end. While Bob was away it was
        /// still on offer, and if it stays there the next stranger takes it and
        /// their first message is unreadable.
        /// </remarks>
        [Test]
        public async Task WhatWasSentEncryptedToSomebodyAwayIsReadOnTheirReturn()
        {

            var aliceJid  = JID.Parse($"{User}@{PeerDomain}");
            var bobJid    = JID.Parse($"{User2}@{PeerDomain}");
            var keys      = Path.Combine(Path.GetTempPath(), $"omemo-{Guid.NewGuid():N}.json");

            try
            {

                // The run that publishes the keys, and ends.
                var before    = await ConnectAsync(User2);

                Assert.That(await before.EnableOmemoAsync(new OmemoFileStore(keys)), Is.True,
                            $"Bob could not switch OMEMO on against {PeerName}.");

                var device    = before.Omemo!.Identity.DeviceId;
                var offered   = before.Omemo.Identity.Bundle().PreKeys.Select(key => key.Id).ToArray();
                var address   = before.FullJid;

                await before.DisconnectAsync();


                var alice     = await ConnectAsync();

                var sessions  = new OmemoMemoryStore();

                Assert.That(await alice.EnableOmemoAsync(sessions), Is.True,
                            $"Alice could not switch OMEMO on against {PeerName}.");

                await WaitUntilGoneAsync(alice, address);

                var said      = new[] { $"first {Guid.NewGuid():N}", $"second {Guid.NewGuid():N}" };

                foreach (var line in said)
                {

                    var sent = await alice.SendEncryptedMessageAsync(bobJid, line);

                    Assert.That(sent.MessageId, Is.Not.Null, "Nothing was sent.");

                    Assert.That(sent.Skipped.Where (skipped => skipped.Jid.Bare == bobJid && skipped.DeviceId == device).
                                             Select(skipped => skipped.Reason),
                                Is.Empty,
                                "The device this round is about was left out.");

                }

                // A server handles one stream's stanzas in order (RFC 6120,
                // section 10.1), so this answer says both have been put aside.
                Assert.That(await alice.PingAsync(), Is.Not.Null,
                            $"{PeerName} did not answer, so there is no knowing whether it has put " +
                            "the two messages aside yet.");


                // The run that comes back.
                var heard     = new ConcurrentQueue<(XMPPMessage Message, OmemoDecrypted Omemo)>();

                var bob       = await ConnectAsync(User2, client => {

                                    client.UseOmemo(new OmemoFileStore(keys));

                                    client.OnEncryptedMessage += (t, s, message, omemo, ct) =>
                                    {
                                        if (said.Contains(message.Body))
                                            heard.Enqueue((message, omemo));
                                        return Task.CompletedTask;
                                    };

                                });

                Assert.That(bob.Omemo!.Identity.DeviceId, Is.EqualTo(device),
                            "Bob came back as another device, so this measures nothing.");

                await WaitFor(() => heard.Count >= said.Length,
                              $"what {PeerName} kept for Bob, decrypted ({heard.Count} of {said.Length})");

                Assert.That(heard.Select(entry => entry.Message.Body), Is.EqualTo(said),
                            "Not once each and in the order they were written.");

                Assert.Multiple(() =>
                {

                    Assert.That(heard.Select(entry => entry.Message.IsDelayed), Is.All.True,
                                "Without the stamp of XEP-0203 these did not come out of the " +
                                "server's store, and Bob was not away after all.");

                    Assert.That(heard.Select(entry => entry.Omemo.EnvelopeFrom?.Bare), Is.All.EqualTo(aliceJid),
                                "The envelope names somebody else.");

                });


                // And announced as ever, now that there is a connection.
                Assert.That(await bob.EnableOmemoAsync(new OmemoFileStore(keys)), Is.True,
                            "Bob could not announce his device after coming back.");

                var (bundle, _) = await alice.Connection.FetchOmemoBundleAsync(bobJid, device);

                Assert.That(bundle, Is.Not.Null, $"{PeerName} has no bundle for Bob's device any more.");

                var onOffer   = bundle!.PreKeys.Select(key => key.Id).ToArray();

                Assert.Multiple(() =>
                {

                    Assert.That(offered.Except(onOffer).Count(), Is.EqualTo(1),
                                "One prekey was spent, and one has to be gone from the bundle.");

                    Assert.That(onOffer, Has.Length.EqualTo(offered.Length),
                                "The spent prekey was not replaced.");

                });


                // Bob has read and said nothing, and Alice knows that he can read
                // her: the key exchange does not go along any more.
                await WaitFor(() => sessions.LoadSession(bobJid.ToString(), device)?.Origin?.Answered == true,
                              $"the empty message of Bob's client, by way of {PeerName}");

                var third     = $"third {Guid.NewGuid():N}";
                var outgoing  = MessagesOf(alice);
                var atBob     = new ConcurrentQueue<String>();

                bob.OnEncryptedMessage += (t, s, message, omemo, ct) =>
                {
                    atBob.Enqueue(message.Body);
                    return Task.CompletedTask;
                };

                var sentThird = await alice.SendEncryptedMessageAsync(bobJid, third);

                await WaitFor(() => atBob.Contains(third), "Alice's third message");

                var itsKeys   = XElement.Parse(outgoing.First(m => m.StartsWith(">>> ",        StringComparison.Ordinal) &&
                                                                   m.Contains(sentThird.MessageId!, StringComparison.Ordinal))[4..]).
                                    Descendants().
                                    Where(e => e.Name.LocalName == "key" && e.Attribute("rid")?.Value == device.ToString()).
                                    ToArray();

                Assert.That(itsKeys,                                 Has.Length.EqualTo(1));
                Assert.That(itsKeys[0].Attribute("kex")?.Value,      Is.Null,
                            "Bob's client has answered, and the key exchange goes along all the same.");


                // The session stands in both directions.
                var answered  = new ConcurrentQueue<String>();
                alice.OnEncryptedMessage += (t, s, message, omemo, ct) =>
                {
                    answered.Enqueue(message.Body);
                    return Task.CompletedTask;
                };

                var answer    = $"back again {Guid.NewGuid():N}";
                await bob.SendEncryptedMessageAsync(aliceJid, answer);

                await WaitFor(() => answered.Contains(answer), "Bob's encrypted answer");

            }
            finally
            {
                File.Delete(keys);
            }

        }

        #endregion

    }

}
