"""Local accounting entry only. Run on the administrator's host after a confirmed external sale."""
import argparse
import os
import sqlite3
import time
from datetime import datetime,timezone

def main():
    parser=argparse.ArgumentParser(description="Registrar ou estornar uma venda externa já confirmada pelo responsável.")
    parser.add_argument('email',help='Email da sessão Google verificada do comprador')
    parser.add_argument('expiry',help='Vencimento ISO com fuso (ex. 2027-04-01T00:00:00Z), lifetime ou refund')
    args=parser.parse_args()
    if args.expiry=='lifetime':
        end=253402300799
    elif args.expiry=='refund':
        end=0
    else:
        expiry=datetime.fromisoformat(args.expiry)
        if expiry.tzinfo is None or expiry.timestamp()<=time.time():
            parser.error('Use o término futuro do período pago, incluindo o fuso horário.')
        end=int(expiry.timestamp())
    path=os.environ['DB_PATH']
    if not os.path.isabs(path) or not os.path.isfile(path):
        parser.error('Selecione o banco de produção existente.')
    con=sqlite3.connect(path)
    try:
        with con:
            users=con.execute('SELECT DISTINCT uid FROM sessions WHERE email=? AND until>?',
                (args.email,int(time.time()))).fetchall()
            if len(users)!=1:parser.error('É necessária uma única conta verificada conectada com esse email.')
            uid=users[0][0]
            if end:
                con.execute('INSERT INTO sales VALUES(?,?) ON CONFLICT(uid) DO UPDATE SET until=excluded.until',(uid,end))
            else:
                con.execute('DELETE FROM sales WHERE uid=?',(uid,))
        print('Registro atualizado. O comprador pode atualizar o plano.')
    finally:
        con.close()
if __name__=='__main__':main()
