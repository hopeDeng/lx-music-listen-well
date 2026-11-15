import { Buffer } from 'buffer'

export const btoa = input => Buffer.from(String(input), 'binary').toString('base64')
export const atob = input => Buffer.from(String(input), 'base64').toString('binary')
